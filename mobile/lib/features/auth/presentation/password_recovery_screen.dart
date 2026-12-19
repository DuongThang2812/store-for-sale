import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/widgets/app_button.dart';
import '../domain/auth_repository.dart';
import 'auth_controller.dart';

enum RecoveryStep { requestEmail, verifyOtp, newPassword, success }

/// Màn hình Khôi phục Mật khẩu bằng OTP cho Mobile Android.
///
/// Tuân thủ quy định bảo mật:
/// - Giữ mã OTP dạng chuỗi String để bảo toàn số 0 ở đầu (ví dụ: '01234567').
/// - Giới hạn gửi lại mã tối thiểu 60 giây (cooldown timer).
/// - Chỉ cho phép đặt mật khẩu mới khi đã xác thực mã OTP thành công.
/// - Không tự động đăng nhập vào cửa hàng; yêu cầu đăng nhập lại bằng mật khẩu mới.
class PasswordRecoveryScreen extends StatefulWidget {
  final AuthRepository authRepository;
  final AuthController? authController;
  final String? initialEmail;

  const PasswordRecoveryScreen({
    super.key,
    required this.authRepository,
    this.authController,
    this.initialEmail,
  });

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _repeatPasswordController = TextEditingController();

  RecoveryStep _step = RecoveryStep.requestEmail;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;
  String? _infoMessage;

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!.trim();
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _repeatPasswordController.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldownSeconds = 0);
      } else {
        if (mounted) setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _handleRequestOtp() async {
    if (!_emailFormKey.currentState!.validate()) return;
    if (_cooldownSeconds > 0) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    final email = _emailController.text.trim().toLowerCase();

    try {
      if (widget.authController != null) {
        await widget.authController!.sendPasswordResetEmail(email);
      } else {
        await widget.authRepository.sendPasswordResetEmail(email);
      }

      if (!mounted) return;
      _startCooldown(60);
      setState(() {
        _infoMessage = 'Nếu email tồn tại trong hệ thống, mã xác nhận OTP 8 chữ số sẽ được gửi.';
        _step = RecoveryStep.verifyOtp;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppError
          ? e.message
          : e.toString().replaceFirst('Exception: ', '');
      setState(() => _errorMessage = msg);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (!_otpFormKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    final email = _emailController.text.trim().toLowerCase();
    // Giữ nguyên chuỗi để bảo tồn số 0 ở đầu (ví dụ: '01234567')
    final otp = _otpController.text.trim();

    try {
      if (widget.authController != null) {
        await widget.authController!.verifyRecoveryOtp(email, otp);
      } else {
        final user = await widget.authRepository.verifyRecoveryOtp(email, otp);
        if (user == null) {
          throw const AppError(
            code: 'INVALID_OTP',
            message: 'Mã xác nhận không đúng hoặc đã hết hạn.',
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _step = RecoveryStep.newPassword;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppError
          ? e.message
          : e.toString().replaceFirst('Exception: ', '');
      setState(() => _errorMessage = msg);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleUpdatePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;

    final newPass = _newPasswordController.text;
    final repeatPass = _repeatPasswordController.text;

    if (newPass != repeatPass) {
      setState(() => _errorMessage = 'Hai lần nhập mật khẩu chưa giống nhau.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.authController != null) {
        await widget.authController!.completePasswordRecovery(newPass);
      } else {
        await widget.authRepository.updatePassword(newPass);
      }

      if (!mounted) return;
      setState(() {
        _step = RecoveryStep.success;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppError
          ? e.message
          : e.toString().replaceFirst('Exception: ', '');
      setState(() => _errorMessage = msg);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Khôi phục mật khẩu'),
        elevation: 0,
        leading: IconButton(
          tooltip: 'Quay lại',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            widget.authController?.clearRecoveryState();
            Navigator.of(context).pop();
          },
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 20.0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFDC2626),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF991B1B),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_infoMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF86EFAC)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF16A34A),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _infoMessage!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF166534),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_step == RecoveryStep.requestEmail)
                    _buildRequestEmailForm(),
                  if (_step == RecoveryStep.verifyOtp) _buildVerifyOtpForm(),
                  if (_step == RecoveryStep.newPassword)
                    _buildNewPasswordForm(),
                  if (_step == RecoveryStep.success) _buildSuccessView(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRequestEmailForm() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Quên mật khẩu?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Nhập địa chỉ email đăng ký để nhận mã xác nhận OTP 8 chữ số (hiệu lực trong 10 phút).',
            style: TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 24),
          const Text(
            'Email *',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('recovery_email_input'),
            autofillHints: const [AutofillHints.email],
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'ten@example.com',
              prefixIcon: Icon(Icons.email_outlined, size: 20),
            ),
            validator: (v) {
              final val = v?.trim() ?? '';
              if (val.isEmpty) return 'Vui lòng nhập địa chỉ email.';
              if (!val.contains('@') || !val.contains('.')) {
                return 'Địa chỉ email không hợp lệ.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          AppButton(
            key: const ValueKey('btn_send_recovery_otp'),
            label: _cooldownSeconds > 0
                ? 'Gửi lại sau ${_cooldownSeconds}s'
                : 'Gửi mã xác nhận OTP',
            icon: Icons.send_rounded,
            isLoading: _isLoading,
            onPressed: _cooldownSeconds > 0 ? null : _handleRequestOtp,
          ),
          const SizedBox(height: 16),
          TextButton(
            key: const ValueKey('btn_already_have_otp'),
            onPressed: () {
              setState(() {
                _errorMessage = null;
                _step = RecoveryStep.verifyOtp;
              });
            },
            child: const Text('Tôi đã có mã xác nhận OTP'),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyOtpForm() {
    return Form(
      key: _otpFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Nhập mã xác nhận OTP',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Mã xác nhận 8 chữ số đã được gửi tới ${_emailController.text.trim()}. Mã có hiệu lực 10 phút.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 24),
          const Text(
            'Mã OTP (8 chữ số) *',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('recovery_otp_input'),
            autofillHints: const [AutofillHints.oneTimeCode],
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: const InputDecoration(
              hintText: 'Ví dụ: 01234567',
              prefixIcon: Icon(Icons.pin_outlined, size: 20),
              counterText: '',
            ),
            validator: (v) {
              final val = v?.trim() ?? '';
              if (val.isEmpty) return 'Vui lòng nhập mã OTP.';
              if (!RegExp(r'^[0-9]{8}$').hasMatch(val)) {
                return 'Mã OTP phải có đúng 8 chữ số.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          AppButton(
            key: const ValueKey('btn_verify_otp'),
            label: 'Xác thực mã OTP',
            icon: Icons.check_circle_outline_rounded,
            isLoading: _isLoading,
            onPressed: _handleVerifyOtp,
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                key: const ValueKey('btn_resend_otp'),
                onPressed: _cooldownSeconds > 0 || _isLoading
                    ? null
                    : _handleRequestOtp,
                child: Text(
                  _cooldownSeconds > 0
                      ? 'Gửi lại sau ${_cooldownSeconds}s'
                      : 'Gửi lại mã mới',
                ),
              ),
              TextButton(
                key: const ValueKey('btn_change_email'),
                onPressed: () {
                  setState(() {
                    _errorMessage = null;
                    _step = RecoveryStep.requestEmail;
                  });
                },
                child: const Text('Đổi email'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNewPasswordForm() {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Đặt mật khẩu mới',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Mật khẩu cần từ 8 đến 72 ký tự, bao gồm cả chữ và số.',
            style: TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 24),
          const Text(
            'Mật khẩu mới *',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('recovery_new_password_input'),
            autofillHints: const [AutofillHints.newPassword],
            controller: _newPasswordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              hintText: 'Tối thiểu 8 ký tự, có chữ và số',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (v) {
              final val = v ?? '';
              if (val.isEmpty) return 'Vui lòng nhập mật khẩu mới.';
              if (val.length < 8 || val.length > 72) {
                return 'Mật khẩu phải từ 8 đến 72 ký tự.';
              }
              if (!RegExp(r'[a-zA-Z]').hasMatch(val) ||
                  !RegExp(r'[0-9]').hasMatch(val)) {
                return 'Mật khẩu phải bao gồm cả chữ và số.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'Nhập lại mật khẩu mới *',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('recovery_repeat_password_input'),
            autofillHints: const [AutofillHints.newPassword],
            controller: _repeatPasswordController,
            obscureText: _obscurePassword,
            decoration: const InputDecoration(
              hintText: 'Nhập lại mật khẩu mới',
              prefixIcon: Icon(Icons.lock_outline, size: 20),
            ),
            validator: (v) {
              final val = v ?? '';
              if (val.isEmpty) return 'Vui lòng nhập lại mật khẩu.';
              if (val != _newPasswordController.text) {
                return 'Hai lần nhập mật khẩu chưa giống nhau.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          AppButton(
            key: const ValueKey('btn_submit_new_password'),
            label: 'Lưu mật khẩu mới',
            icon: Icons.save_outlined,
            isLoading: _isLoading,
            onPressed: _handleUpdatePassword,
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: Color(0xFFDCFCE7),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF16A34A),
              size: 44,
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Đặt lại mật khẩu thành công!',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        const Text(
          'Mật khẩu của bạn đã được cập nhật thành công. Vui lòng đăng nhập lại bằng mật khẩu mới để bắt đầu sử dụng.',
          style: TextStyle(fontSize: 13, height: 1.5),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        AppButton(
          key: const ValueKey('btn_back_to_login_after_success'),
          label: 'Đăng nhập ngay',
          icon: Icons.login_rounded,
          onPressed: () {
            widget.authController?.clearRecoveryState();
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
