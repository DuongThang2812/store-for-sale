import 'dart:async';

import '../../../core/errors/app_error.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_state.dart';

/// Triển khai AuthRepository in-memory cho môi trường test và dev offline.
class AuthRepositoryImpl implements AuthRepository {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _currentUser;

  AuthRepositoryImpl({AuthUser? initialUser}) : _currentUser = initialUser;

  @override
  Stream<AuthUser?> get authStateChanges => _controller.stream;

  @override
  Future<AuthUser?> signInWithEmail(String email, String password) async {
    final user = AuthUser(
      id: 'mock-user-${email.hashCode}',
      email: email,
      displayName: email.split('@').first,
      accessToken: 'mock-token-${DateTime.now().millisecondsSinceEpoch}',
    );
    setSession(user);
    return user;
  }

  @override
  Future<AuthUser?> signUpWithEmail(
    String email,
    String password, {
    String? displayName,
  }) async {
    final user = AuthUser(
      id: 'mock-user-${email.hashCode}',
      email: email,
      displayName: displayName ?? email.split('@').first,
      accessToken: 'mock-token-${DateTime.now().millisecondsSinceEpoch}',
    );
    setSession(user);
    return user;
  }

  @override
  Future<void> signInWithGoogle() async {
    final user = AuthUser(
      id: 'google-user-001',
      email: 'google.user@example.com',
      displayName: 'Google User',
      accessToken: 'google-mock-token-${DateTime.now().millisecondsSinceEpoch}',
    );
    setSession(user);
  }

  @override
  Future<AuthUser?> getCurrentUser() async {
    return _currentUser;
  }

  @override
  Future<String?> getAccessToken() async {
    return _currentUser?.accessToken;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  String? lastResetEmailRequested;
  String? lastVerifiedOtp;

  @override
  Future<void> sendPasswordResetEmail(
    String email, {
    String? redirectTo,
    String? captchaToken,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalized)) {
      throw const AppError(
        code: 'INVALID_EMAIL',
        message: 'Vui lòng nhập địa chỉ email hợp lệ.',
      );
    }
    if (normalized.contains('ratelimit')) {
      throw const AppError(
        code: 'RATE_LIMITED',
        message:
            'Bạn đã yêu cầu gửi email quá nhiều lần. Vì lý do an toàn, vui lòng chờ 1–2 phút rồi thử lại.',
      );
    }
    lastResetEmailRequested = normalized;
  }

  @override
  Future<AuthUser?> verifyRecoveryOtp(
    String email,
    String token, {
    String? captchaToken,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedToken = token.trim();

    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalizedEmail)) {
      throw const AppError(
        code: 'INVALID_EMAIL',
        message: 'Vui lòng nhập địa chỉ email hợp lệ.',
      );
    }
    if (normalizedToken.isEmpty) {
      throw const AppError(
        code: 'INVALID_OTP',
        message: 'Vui lòng nhập mã xác nhận OTP.',
      );
    }
    if (normalizedToken.length < 6 || normalizedToken.length > 10) {
      throw const AppError(
        code: 'INVALID_OTP',
        message: 'Mã xác nhận OTP phải gồm 6–8 chữ số.',
      );
    }
    if (normalizedToken == 'expired') {
      throw const AppError(
        code: 'OTP_EXPIRED',
        message:
            'Mã xác nhận đã hết hạn (sau 10 phút). Vui lòng yêu cầu mã mới.',
      );
    }
    if (normalizedToken == 'invalid' || normalizedToken == '99999999') {
      throw const AppError(
        code: 'INVALID_OTP',
        message:
            'Mã xác nhận không đúng, đã hết hạn hoặc đã được sử dụng. Vui lòng kiểm tra lại hoặc yêu cầu mã mới.',
      );
    }

    lastVerifiedOtp = normalizedToken;
    final user = AuthUser(
      id: 'mock-recovery-${normalizedEmail.hashCode}',
      email: normalizedEmail,
      displayName: normalizedEmail.split('@').first,
      accessToken: 'mock-recovery-token-${DateTime.now().millisecondsSinceEpoch}',
    );
    setSession(user);
    return user;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    final trimmed = newPassword.trim();
    if (trimmed.length < 8 || trimmed.length > 72) {
      throw const AppError(
        code: 'WEAK_PASSWORD',
        message: 'Mật khẩu phải có từ 8 đến 72 ký tự.',
      );
    }
    final hasLetter = RegExp(r'[a-zA-Z]').hasMatch(trimmed);
    final hasDigit = RegExp(r'[0-9]').hasMatch(trimmed);
    if (!hasLetter || !hasDigit) {
      throw const AppError(
        code: 'WEAK_PASSWORD',
        message: 'Mật khẩu phải bao gồm cả chữ và số.',
      );
    }

    _currentUser = null;
    _controller.add(null);
  }

  /// Hàm hỗ trợ cập nhật phiên cho việc kiểm thử và chạy thử nghiệm
  void setSession(AuthUser? user) {
    _currentUser = user;
    _controller.add(user);
  }

  @override
  void dispose() {
    _controller.close();
  }
}
