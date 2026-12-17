import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String newRequestId() {
  final rng = Random.secure();
  final bytes = List.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  return [
    for (var i = 0; i < 16; i++)
      '${[4, 6, 8, 10].contains(i) ? '-' : ''}${bytes[i].toRadixString(16).padLeft(2, '0')}',
  ].join();
}

final _pending = <String, Future<dynamic>>{};

Future<dynamic> submitOnce(
  SupabaseClient client,
  String rpc,
  Map<String, dynamic> params,
) {
  final user = client.auth.currentUser?.id;
  if (user == null) throw const AuthException('Cần đăng nhập lại.');
  return journaled(user, rpc, params, (payload) {
    if (client.auth.currentUser?.id != user) {
      throw const AuthException('Phiên đã thay đổi.');
    }
    if (const bool.fromEnvironment('BIN_EDGE_OPERATIONS')) {
      return client.functions
          .invoke('store-api/operations/$rpc', body: payload)
          .then((response) => response.data['data']);
    }
    return client.rpc(rpc, params: payload);
  });
}

// Persist only a digest and UUID. Never replay automatically after a timeout.
Future<dynamic> journaled(
  String user,
  String rpc,
  Map<String, dynamic> params,
  Future<dynamic> Function(Map<String, dynamic>) send,
) {
  final intent = Map.of(params)..remove('p_request_id');
  final key =
      'bin.pending.${sha256.convert(utf8.encode(jsonEncode([user, rpc, intent])))}';
  return _pending.putIfAbsent(key, () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(key) ?? params['p_request_id'] as String;
      if (!await prefs.setString(key, id)) {
        throw StateError('Không lưu được mã giao dịch.');
      }
      final result = await send({...params, 'p_request_id': id});
      if (result is! Map || result['duplicate'] is! bool) {
        throw StateError('Chưa xác nhận được giao dịch.');
      }
      if (!await prefs.remove(key)) throw StateError('Cần đối soát giao dịch.');
      return result;
    } finally {
      _pending.remove(key);
    }
  });
}
