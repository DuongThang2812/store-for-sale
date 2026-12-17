import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/config/app_config.dart';
import 'package:mobile/core/errors/app_error.dart';
import 'package:mobile/features/auth/data/auth_repository_impl.dart';
import 'package:mobile/features/auth/domain/auth_state.dart';
import 'package:mobile/features/auth/presentation/auth_controller.dart';
import 'package:mobile/features/auth/presentation/password_recovery_screen.dart';
import 'package:mobile/features/stores/domain/store_models.dart';
import 'package:mobile/features/stores/domain/store_repository.dart';

class MockStoreRepository implements StoreRepository {
  StoreDto? activeStore;

  @override
  Future<List<StoreDto>> getStores() async => [];

  @override
  Future<String> createStore({
    required String name,
    required String businessType,
  }) async => 'new-store-id';

  @override
  Future<StoreDto?> getActiveStore() async => activeStore;

  @override
  Future<void> setActiveStore(StoreDto store) async {
    activeStore = store;
  }

  @override
  Future<void> clearActiveStore() async {
    activeStore = null;
  }
}

void main() {
  group('AuthController Password Recovery Unit Tests', () {
    late AuthRepositoryImpl authRepo;
    late MockStoreRepository storeRepo;
    late AppConfig config;
    late AuthController controller;

    setUp(() {
      authRepo = AuthRepositoryImpl();
      storeRepo = MockStoreRepository();
      config = const AppConfig(
        apiBaseUrl: 'https://example.com/api',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'valid_anon_key_mock',
        isOtpRecoveryEnabled: true,
      );
      controller = AuthController(
        authRepository: authRepo,
        storeRepository: storeRepo,
        config: config,
      );
    });

    tearDown(() {
      controller.dispose();
      authRepo.dispose();
    });

    test('initial state has no recovery session', () {
      expect(controller.isRecoverySession, isFalse);
      expect(controller.recoveryEmail, isNull);
    });

    test('sendPasswordResetEmail records requested email', () async {
      await controller.sendPasswordResetEmail('shop@taphoabin.vn');
      expect(authRepo.lastResetEmailRequested, 'shop@taphoabin.vn');
      expect(controller.error, isNull);
    });

    test('sendPasswordResetEmail catches and exposes rate limit 429', () async {
      await expectLater(
        () => controller.sendPasswordResetEmail('ratelimit@example.com'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'RATE_LIMITED')),
      );
      expect(controller.error?.code, 'RATE_LIMITED');
    });

    test('verifyRecoveryOtp preserves leading zero string and sets recovery session', () async {
      const email = 'owner@bin.vn';
      const otpWithLeadingZero = '01234567';

      final user = await controller.verifyRecoveryOtp(email, otpWithLeadingZero);

      expect(user, isNotNull);
      expect(authRepo.lastVerifiedOtp, '01234567'); // Preserved leading zero string
      expect(controller.isRecoverySession, isTrue);
      expect(controller.recoveryEmail, email);
    });

    test('verifyRecoveryOtp rejects invalid or expired OTP', () async {
      expect(
        () => controller.verifyRecoveryOtp('owner@bin.vn', 'invalid'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'INVALID_OTP')),
      );

      expect(
        () => controller.verifyRecoveryOtp('owner@bin.vn', 'expired'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'OTP_EXPIRED')),
      );
    });

    test('recovery session blocks transition to store or home screen', () async {
      storeRepo.activeStore = const StoreDto(
        id: 's-1',
        name: 'Tiệm BIN',
        slug: 'tiem-bin',
        role: 'owner',
        storeType: 'groceries',
        currency: 'VND',
        timezone: 'Asia/Ho_Chi_Minh',
        permissions: StorePermissions(
          canSell: true,
          canManageInventory: true,
          canViewReports: true,
          canManageStaff: true,
        ),
      );

      // Verify OTP -> sets _isRecoverySession = true
      await controller.verifyRecoveryOtp('owner@bin.vn', '01234567');

      // Emitting another user event while in recovery should NOT navigate to ready
      authRepo.setSession(
        const AuthUser(id: 'temp-recovery', email: 'owner@bin.vn'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Status should remain checked/signedOut and NOT ready
      expect(controller.status, isNot(AuthStatus.ready));
      expect(controller.status, isNot(AuthStatus.signedInNeedsStore));
    });

    test('completePasswordRecovery requires active recovery session', () async {
      controller.clearRecoveryState();
      expect(
        () => controller.completePasswordRecovery('NewValidPass123'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'NO_RECOVERY_SESSION')),
      );
    });

    test('completePasswordRecovery rejects weak password under 8 chars or no numbers', () async {
      await controller.verifyRecoveryOtp('owner@bin.vn', '01234567');

      expect(
        () => controller.completePasswordRecovery('short1'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'WEAK_PASSWORD')),
      );

      expect(
        () => controller.completePasswordRecovery('onlylettersnomumber'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'WEAK_PASSWORD')),
      );
    });

    test('completePasswordRecovery succeeds and cleans up recovery session', () async {
      await controller.verifyRecoveryOtp('owner@bin.vn', '01234567');
      expect(controller.isRecoverySession, isTrue);

      await controller.completePasswordRecovery('ValidNewPass2026');

      expect(controller.isRecoverySession, isFalse);
      expect(controller.recoveryEmail, isNull);
      expect(controller.user, isNull);
      expect(controller.status, AuthStatus.signedOut);
    });
  });

  group('PasswordRecoveryScreen Widget Tests', () {
    late AuthRepositoryImpl authRepo;
    late MockStoreRepository storeRepo;
    late AppConfig config;
    late AuthController controller;

    setUp(() {
      authRepo = AuthRepositoryImpl();
      storeRepo = MockStoreRepository();
      config = const AppConfig(
        apiBaseUrl: 'https://example.com/api',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: 'valid_anon_key_mock',
        isOtpRecoveryEnabled: true,
      );
      controller = AuthController(
        authRepository: authRepo,
        storeRepository: storeRepo,
        config: config,
      );
    });

    tearDown(() {
      controller.dispose();
      authRepo.dispose();
    });

    testWidgets('full OTP recovery UI journey: email -> OTP with leading zero -> new password -> success',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordRecoveryScreen(
            authRepository: authRepo,
            authController: controller,
          ),
        ),
      );

      // Step 1: Request Email Form
      expect(find.byKey(const ValueKey('recovery_email_input')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_send_recovery_otp')), findsOneWidget);

      // Enter valid email
      await tester.enterText(
        find.byKey(const ValueKey('recovery_email_input')),
        'owner@taphoabin.vn',
      );
      await tester.tap(find.byKey(const ValueKey('btn_send_recovery_otp')));
      await tester.pumpAndSettle();

      // Step 2: Verify OTP Form
      expect(find.byKey(const ValueKey('recovery_otp_input')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_verify_otp')), findsOneWidget);

      // Enter OTP code with leading zero: '01234567'
      await tester.enterText(
        find.byKey(const ValueKey('recovery_otp_input')),
        '01234567',
      );
      await tester.tap(find.byKey(const ValueKey('btn_verify_otp')));
      await tester.pumpAndSettle();

      // Step 3: New Password Form
      expect(find.byKey(const ValueKey('recovery_new_password_input')), findsOneWidget);
      expect(find.byKey(const ValueKey('recovery_repeat_password_input')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_submit_new_password')), findsOneWidget);

      // Enter mismatched passwords
      await tester.enterText(
        find.byKey(const ValueKey('recovery_new_password_input')),
        'NewSecret123',
      );
      await tester.enterText(
        find.byKey(const ValueKey('recovery_repeat_password_input')),
        'DifferentSecret123',
      );
      await tester.tap(find.byKey(const ValueKey('btn_submit_new_password')));
      await tester.pumpAndSettle();
      expect(find.text('Hai lần nhập mật khẩu chưa giống nhau.'), findsOneWidget);

      // Enter matching valid passwords
      await tester.enterText(
        find.byKey(const ValueKey('recovery_repeat_password_input')),
        'NewSecret123',
      );
      await tester.tap(find.byKey(const ValueKey('btn_submit_new_password')));
      await tester.pumpAndSettle();

      // Step 4: Success View
      expect(find.text('Đặt lại mật khẩu thành công!'), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_back_to_login_after_success')), findsOneWidget);
    });

    testWidgets('rate limit 429 displays Vietnamese cooldown notice', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordRecoveryScreen(
            authRepository: authRepo,
            authController: controller,
          ),
        ),
      );

      // Enter ratelimit email
      await tester.enterText(
        find.byKey(const ValueKey('recovery_email_input')),
        'ratelimit@bin.vn',
      );
      await tester.tap(find.byKey(const ValueKey('btn_send_recovery_otp')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Bạn đã yêu cầu gửi email quá nhiều lần'),
        findsOneWidget,
      );
    });

    testWidgets('already have OTP jumps directly to OTP verification form', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PasswordRecoveryScreen(
            authRepository: authRepo,
            authController: controller,
            initialEmail: 'saved@bin.vn',
          ),
        ),
      );

      expect(find.byKey(const ValueKey('btn_already_have_otp')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('btn_already_have_otp')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('recovery_otp_input')), findsOneWidget);
      expect(find.textContaining('saved@bin.vn'), findsOneWidget);
    });
  });
}
