import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/request_journal.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('retry reuses UUID, independent sales do not', () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <String>[];
    Future<dynamic> attempt() => journaled(
      'user',
      'sale',
      {'p_store_id': 'store', 'p_request_id': newRequestId()},
      (p) async {
        sent.add(p['p_request_id'] as String);
        if (sent.length == 1) throw StateError('timeout');
        return {'duplicate': sent.length == 2};
      },
    );
    await expectLater(attempt(), throwsStateError);
    await Future.wait([attempt(), attempt()]);
    await attempt();
    expect(sent.length, 3);
    expect(
      sent.first,
      matches(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ),
      ),
    );
    expect(sent[0], sent[1]);
    expect(sent[2], isNot(sent[0]));
  });
}
