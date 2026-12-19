import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';

import '../../../core/widgets/app_button.dart';
import '../data/auth_repository_impl.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_state.dart';
import 'auth_controller.dart';
import 'password_recovery_screen.dart';

/// Màn hình Đăng nhập & Đăng ký (Phần 3).
///
/// Hỗ trợ:
/// - Đăng nhập bằng Email & Mật khẩu
/// - Đăng ký tài khoản mới bằng Email & Mật khẩu
/// - Đăng nhập Google OAuth (với Deep Link callback trên Android)
/// - Cung cấp nút Dev Test Session cho kiểm thử cục bộ.
class LoginScreen extends StatefulWidget {
  final AuthRepository authRepository;
  final AuthController? authController;

  const LoginScreen({
    super.key,
    required this.authRepository,
    this.authController,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (widget.authController != null) {
        if (_isSignUp) {
          await widget.authController!.signUpWithEmail(
            email,
            password,
            displayName: _nameController.text.trim(),
          );
        } else {
          await widget.authController!.signInWithEmail(email, password);
        }
        if (widget.authController!.error != null) {
          if (!mounted) return;
          setState(() {
            _errorMessage = widget.authController!.error!.message;
          });
        }
      } else {
        if (_isSignUp) {
          await widget.authRepository.signUpWithEmail(
            email,
            password,
            displayName: _nameController.text.trim(),
          );
        } else {
          await widget.authRepository.signInWithEmail(email, password);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.authController != null) {
        await widget.authController!.signInWithGoogle();
        if (widget.authController!.error != null) {
          if (!mounted) return;
          setState(() {
            _errorMessage = widget.authController!.error!.message;
          });
        }
      } else {
        await widget.authRepository.signInWithGoogle();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _openRecovery() async {
    try {
      if (await const MethodChannel('bin/recovery')
              .invokeMethod<bool>('openRecovery') ==
          true) {
        return;
      }
    } on PlatformException {
      // A device without a browser can still copy the public URL.
    } on MissingPluginException {
      // Widget tests and other hosts.
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đặt lại mật khẩu trên web'),
        content: const SelectableText(
          'Mở https://tap-hoa-bin.pages.dev/login?mode=forgot trong trình duyệt, nhập email và mở liên kết trong cùng trình duyệt. Sau đó quay lại ứng dụng để đăng nhập.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  void _onDevTestLogin() {
    if (widget.authRepository is AuthRepositoryImpl) {
      (widget.authRepository as AuthRepositoryImpl).setSession(
        const AuthUser(
          id: 'test-user-0001',
          email: 'demo@tap-hoa-bin.vn',
          displayName: 'Nhân viên Thử nghiệm',
          accessToken: 'mock-jwt-token-for-dev-session',
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Chế độ thử nghiệm offline chỉ khả dụng khi không kết nối Supabase production.',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 32.0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x20059669),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.storefront_rounded,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'BIN POS',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isSignUp
                          ? 'Tạo tài khoản để thiết lập cửa hàng'
                          : 'Đăng nhập để mở quầy bán hàng',
                      style: const TextStyle(fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // Toggle Đăng nhập / Đăng ký
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildToggleTab(
                              title: 'Đăng nhập',
                              isActive: !_isSignUp,
                              onTap: () {
                                if (_isSignUp) {
                                  _formKey.currentState?.reset();
                                  setState(() {
                                    _isSignUp = false;
                                    _errorMessage = null;
                                  });
                                }
                              },
                            ),
                          ),
                          Expanded(
                            child: _buildToggleTab(
                              title: 'Đăng ký',
                              isActive: _isSignUp,
                              onTap: () {
                                if (!_isSignUp) {
                                  _formKey.currentState?.reset();
                                  setState(() {
                                    _isSignUp = true;
                                    _errorMessage = null;
                                  });
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Hiển thị thông báo lỗi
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

                    // Trường Họ tên khi đăng ký
                    if (_isSignUp) ...[
                      const Text(
                        'Họ và tên *',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const ValueKey('signup_name_field'),
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          hintText: 'Nguyễn Văn A',
                          prefixIcon: Icon(Icons.person_outline, size: 20),
                        ),
                        validator: (v) {
                          if (_isSignUp && (v == null || v.trim().isEmpty)) {
                            return 'Vui lòng nhập họ và tên.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Email
                    const Text(
                      'Email *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const ValueKey('auth_email_field'),
                      controller: _emailController,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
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
                    const SizedBox(height: 16),

                    // Mật khẩu
                    const Text(
                      'Mật khẩu *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const ValueKey('auth_password_field'),
                      controller: _passwordController,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        _isSignUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onFieldSubmitted: (_) {
                        if (!_isLoading) _submitForm();
                      },
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        hintText: 'Nhập mật khẩu',
                        helperText: _isSignUp
                            ? 'Từ 8 ký tự, có chữ và số. Tối đa 72 byte.'
                            : null,
                        helperMaxLines: 4,
                        errorMaxLines: 4,
                        prefixIcon: const Icon(Icons.lock_outline, size: 20),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Hiện mật khẩu'
                              : 'Ẩn mật khẩu',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                        ),
                      ),
                      validator: (v) {
                        final val = v ?? '';
                        if (val.isEmpty) return 'Vui lòng nhập mật khẩu.';
                        if (_isSignUp &&
                            (val.length < 8 ||
                                utf8.encode(val).length > 72 ||
                                !RegExp('[a-zA-Z]').hasMatch(val) ||
                                !RegExp('[0-9]').hasMatch(val))) {
                          return 'Cần ít nhất 8 ký tự, gồm chữ và số, tối đa 72 byte.';
                        }
                        return null;
                      },
                    ),
                    if (!_isSignUp) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('btn_forgot_password'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(50, 48),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            if (!AppConfig.fromEnvironment()
                                .isOtpRecoveryEnabled) {
                              _openRecovery();
                              return;
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => PasswordRecoveryScreen(
                                  authRepository: widget.authRepository,
                                  authController: widget.authController,
                                  initialEmail: _emailController.text.trim(),
                                ),
                              ),
                            );
                          },
                          child: const Text(
                            'Quên mật khẩu?',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),

                    // Nút Đăng nhập / Đăng ký
                    AppButton(
                      label: _isSignUp ? 'Tạo tài khoản' : 'Đăng nhập',
                      icon: _isSignUp
                          ? Icons.person_add_outlined
                          : Icons.login_rounded,
                      isLoading: _isLoading,
                      onPressed: _submitForm,
                    ),
                    const SizedBox(height: 16),

                    // Phân cách Hoặc
                    const Row(
                      children: [
                        Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12.0),
                          child: Text(
                            'HOẶC',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Đăng nhập bằng Google
                    AppButton(
                      label: 'Tiếp tục với Google',
                      icon: Icons.g_mobiledata_rounded,
                      isOutlined: true,
                      isLoading: _isLoading,
                      onPressed: _handleGoogleSignIn,
                    ),
                    const SizedBox(height: 24),

                    // Nút Phiên thử nghiệm offline
                    if (widget.authRepository is AuthRepositoryImpl)
                      TextButton.icon(
                        icon: const Icon(Icons.science_outlined, size: 18),
                        label: const Text('Dùng thử ngoại tuyến'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF64748B),
                        ),
                        onPressed: _onDevTestLogin,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToggleTab({
    required String title,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: isActive,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isActive
                ? Theme.of(context).colorScheme.surface
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isActive
                ? const [
                    BoxShadow(
                      color: Color(0x10000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive
                  ? Theme.of(context).colorScheme.onSurface
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
