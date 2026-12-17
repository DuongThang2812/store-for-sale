import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_error.dart';
import '../../stores/domain/store_models.dart';
import '../../stores/domain/store_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_state.dart';

/// Bộ quản lý trạng thái phiên làm việc (Session Controller).
///
/// Quản lý toàn bộ vòng đời phiên:
/// `checking` -> `unconfigured` / `signedOut` / `signedInNeedsStore` / `ready` / `error`.
/// Đảm bảo khi đăng xuất hoặc đổi tài khoản, toàn bộ dữ liệu cửa hàng trong bộ nhớ
/// đều được xóa sạch.
class AuthController extends ChangeNotifier {
  final AuthRepository authRepository;
  final StoreRepository storeRepository;
  final AppConfig config;

  StreamSubscription<AuthUser?>? _authSubscription;

  AuthStatus _status = AuthStatus.checking;
  AuthUser? _user;
  AppError? _error;
  bool _isRecoverySession = false;
  String? _recoveryEmail;
  bool _isDisposed = false;

  AuthController({
    required this.authRepository,
    required this.storeRepository,
    required this.config,
  }) {
    _authSubscription = authRepository.authStateChanges.listen(
      _handleAuthChange,
    );
  }

  StoreDto? _activeStore;
  StoreDto? get activeStore =>
      _status == AuthStatus.ready ? _activeStore : null;

  AuthStatus get status => _status;
  AuthUser? get user => _user;
  AppError? get error => _error;
  bool get isAuthenticated => _user != null;
  bool get isRecoverySession => _isRecoverySession;
  String? get recoveryEmail => _recoveryEmail;

  void clearRecoveryState() {
    _isRecoverySession = false;
    _recoveryEmail = null;
    if (!_isDisposed) notifyListeners();
  }

  /// Khởi tạo và kiểm tra phiên khi ứng dụng mở
  Future<void> initialize() async {
    _error = null;

    if (!config.isConfigured) {
      _status = AuthStatus.unconfigured;
      notifyListeners();
      return;
    }

    _status = AuthStatus.checking;
    notifyListeners();

    try {
      final currentUser = await authRepository.getCurrentUser();
      _user = currentUser;

      if (currentUser == null) {
        _status = AuthStatus.signedOut;
        await storeRepository.clearActiveStore();
      } else {
        final activeStore = await storeRepository.getActiveStore();
        if (activeStore != null) {
          _activeStore = activeStore;
          _status = AuthStatus.ready;
        } else {
          _status = AuthStatus.signedInNeedsStore;
        }
      }
    } catch (e) {
      _status = AuthStatus.error;
      _error = AppError.fromException(e);
    }

    notifyListeners();
  }

  /// Đăng nhập bằng Email và Mật khẩu
  Future<void> signInWithEmail(String email, String password) async {
    _status = AuthStatus.checking;
    _error = null;
    notifyListeners();

    try {
      final u = await authRepository.signInWithEmail(email, password);
      _user = u;
      final activeStore = await storeRepository.getActiveStore();
      if (activeStore != null) {
        _activeStore = activeStore;
        _status = AuthStatus.ready;
      } else {
        _status = AuthStatus.signedInNeedsStore;
      }
    } catch (e) {
      _status = AuthStatus.signedOut;
      _error = AppError.fromException(e);
    }

    notifyListeners();
  }

  /// Đăng ký tài khoản mới bằng Email và Mật khẩu
  Future<void> signUpWithEmail(
    String email,
    String password, {
    String? displayName,
  }) async {
    _status = AuthStatus.checking;
    _error = null;
    notifyListeners();

    try {
      final u = await authRepository.signUpWithEmail(
        email,
        password,
        displayName: displayName,
      );
      _user = u;
      _status = AuthStatus.signedInNeedsStore;
    } catch (e) {
      _status = AuthStatus.signedOut;
      _error = AppError.fromException(e);
    }

    notifyListeners();
  }

  /// Khởi chạy luồng đăng nhập Google OAuth
  Future<void> signInWithGoogle() async {
    _error = null;
    try {
      await authRepository.signInWithGoogle();
      final current = await authRepository.getCurrentUser();
      if (current != null) {
        _user = current;
        final activeStore = await storeRepository.getActiveStore();
        if (activeStore != null) {
          _activeStore = activeStore;
          _status = AuthStatus.ready;
        } else {
          _status = AuthStatus.signedInNeedsStore;
        }
        notifyListeners();
      }
    } catch (e) {
      _error = AppError.fromException(e);
      notifyListeners();
    }
  }

  /// Lắng nghe thay đổi phiên từ Repository
  Future<void> _handleAuthChange(AuthUser? newUser) async {
    if (_isDisposed) return;
    final previousUser = _user;
    _user = newUser;

    // Nếu đổi sang tài khoản khác hoặc đăng xuất, xóa toàn bộ thông tin cửa hàng cũ trong RAM
    if (previousUser?.id != newUser?.id) {
      await storeRepository.clearActiveStore();
    }
    if (_isDisposed) return;

    if (newUser == null) {
      _status = AuthStatus.signedOut;
    } else if (!_isRecoverySession) {
      final activeStore = await storeRepository.getActiveStore();
      if (_isDisposed) return;
      if (activeStore != null) {
        _activeStore = activeStore;
        _status = AuthStatus.ready;
      } else {
        _status = AuthStatus.signedInNeedsStore;
      }
    }

    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Yêu cầu gửi email khôi phục mật khẩu (có thể kèm mã OTP)
  Future<void> sendPasswordResetEmail(
    String email, {
    String? captchaToken,
  }) async {
    _error = null;
    try {
      await authRepository.sendPasswordResetEmail(
        email,
        captchaToken: captchaToken,
      );
    } catch (e) {
      _error = AppError.fromException(e);
      notifyListeners();
      rethrow;
    }
  }

  /// Xác thực mã OTP 8 chữ số cho luồng khôi phục mật khẩu
  Future<AuthUser?> verifyRecoveryOtp(
    String email,
    String token, {
    String? captchaToken,
  }) async {
    _error = null;
    try {
      _isRecoverySession = true;
      _recoveryEmail = email.trim().toLowerCase();
      final user = await authRepository.verifyRecoveryOtp(
        email,
        token,
        captchaToken: captchaToken,
      );
      if (user != null && user.email.toLowerCase() != _recoveryEmail) {
        throw const AppError(
          code: 'RECOVERY_USER_MISMATCH',
          message: 'Phiên xác thực không khớp với tài khoản được yêu cầu.',
        );
      }
      _user = user;
      notifyListeners();
      return user;
    } catch (e) {
      _isRecoverySession = false;
      _recoveryEmail = null;
      _error = AppError.fromException(e);
      notifyListeners();
      rethrow;
    }
  }

  /// Đặt mật khẩu mới và hoàn tất luồng khôi phục
  Future<void> completePasswordRecovery(String newPassword) async {
    if (!_isRecoverySession || _user == null) {
      throw const AppError(
        code: 'NO_RECOVERY_SESSION',
        message: 'Phiên đặt lại mật khẩu không hợp lệ hoặc đã hết hạn.',
      );
    }
    _error = null;
    try {
      await authRepository.updatePassword(newPassword);
      _isRecoverySession = false;
      _recoveryEmail = null;
      _user = null;
      _status = AuthStatus.signedOut;
      await storeRepository.clearActiveStore();
      notifyListeners();
    } catch (e) {
      _error = AppError.fromException(e);
      notifyListeners();
      rethrow;
    }
  }

  /// Gọi khi người dùng chọn một cửa hàng
  Future<void> onStoreSelected(StoreDto store) async {
    await storeRepository.setActiveStore(store);
    _activeStore = store;
    _status = AuthStatus.ready;
    notifyListeners();
  }

  /// Đăng xuất khỏi hệ thống: xóa sạch token và thông tin cửa hàng
  Future<void> signOut() async {
    _status = AuthStatus.checking;
    notifyListeners();

    try {
      await authRepository.signOut();
      await storeRepository.clearActiveStore();
      _user = null;
      _error = null;
      _status = AuthStatus.signedOut;
    } catch (e) {
      _error = AppError.fromException(e);
      _status = AuthStatus.signedOut; // Vẫn đưa về signedOut để không bị kẹt
    }

    notifyListeners();
  }

  /// Thử lại khi gặp lỗi
  Future<void> retry() async {
    await initialize();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }
}
