import 'auth_state.dart';

/// Hợp đồng trừu tượng (abstract interface) cho Auth Repository.
/// Cho phép thay thế bằng Fake/Mock Auth Repository trong các bài kiểm thử tự động.
abstract class AuthRepository {
  /// Luồng sự kiện thay đổi trạng thái đăng nhập
  Stream<AuthUser?> get authStateChanges;

  /// Đăng nhập bằng Email và Mật khẩu
  Future<AuthUser?> signInWithEmail(String email, String password);

  /// Đăng ký tài khoản mới bằng Email và Mật khẩu
  Future<AuthUser?> signUpWithEmail(
    String email,
    String password, {
    String? displayName,
  });

  /// Đăng nhập bằng Google OAuth (hỗ trợ Deep Link callback trên Android)
  Future<void> signInWithGoogle();

  /// Lấy thông tin phiên người dùng hiện tại
  Future<AuthUser?> getCurrentUser();

  /// Lấy access token hiện hành để đính kèm vào `Authorization: Bearer <token>`
  Future<String?> getAccessToken();

  /// Đăng xuất khỏi hệ thống
  Future<void> signOut();

  /// Yêu cầu gửi email khôi phục mật khẩu (có thể kèm mã OTP hoặc hướng dẫn)
  Future<void> sendPasswordResetEmail(
    String email, {
    String? redirectTo,
    String? captchaToken,
  });

  /// Xác thực mã OTP 8 chữ số để tạo phiên khôi phục mật khẩu (chỉ chấp nhận chuỗi)
  Future<AuthUser?> verifyRecoveryOtp(
    String email,
    String token, {
    String? captchaToken,
  });

  /// Đặt mật khẩu mới bằng phiên khôi phục hiện tại và thu hồi các phiên đăng nhập cũ
  Future<void> updatePassword(String newPassword);

  /// Đóng kết nối / giải phóng tài nguyên
  void dispose();
}
