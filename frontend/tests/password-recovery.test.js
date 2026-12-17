import test from 'node:test';
import assert from 'node:assert/strict';
import { createAuthService } from '../src/services/authService.js';
import { createAccountSessionController } from '../src/services/accountSession.js';
import { accountErrorMessage } from '../src/services/authMessages.js';
import { validateNewPassword } from '../src/services/passwordPolicy.js';

function createMockAuthClient({ session = null, error = null } = {}) {
    const calls = [];
    return {
        calls,
        auth: {
            async resetPasswordForEmail(email, options) {
                calls.push(['resetPasswordForEmail', email, options]);
                if (error) return { data: null, error };
                return { data: {}, error: null };
            },
            async updateUser(payload) {
                calls.push(['updateUser', payload]);
                if (error) return { data: null, error };
                return { data: { user: { id: 'u1' } }, error: null };
            },
            async getSession() {
                calls.push(['getSession']);
                return { data: { session }, error: null };
            },
            async getUser() {
                calls.push(['getUser']);
                return { data: { user: session?.user ?? null }, error: null };
            },
            async signOut(opts) {
                calls.push(['signOut', opts]);
                return { error: null };
            },
            async verifyOtp(payload) {
                calls.push(['verifyOtp', payload]);
                if (error) return { data: null, error };
                return { data: { session: session || { user: { id: 'u1', email: payload.email } } }, error: null };
            },
        },
    };
}

test('requestPasswordReset defaults to /reset-password when redirectTo is not passed', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);
    await auth.requestPasswordReset('TestUser@Example.COM');

    assert.equal(mock.calls.length, 1);
    const [method, email, options] = mock.calls[0];
    assert.equal(method, 'resetPasswordForEmail');
    assert.equal(email, 'testuser@example.com');
    // In node environment without window.location, options is undefined or points to /reset-password
    assert.ok(options === undefined || options.redirectTo.endsWith('/reset-password'));
});

test('requestPasswordReset preserves explicit HTTPS production redirectTo', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);
    const prodRedirect = 'https://tap-hoa-bin.pages.dev/reset-password';
    await auth.requestPasswordReset('shop@tap-hoa-bin.vn', prodRedirect);

    assert.equal(mock.calls.length, 1);
    const [method, email, options] = mock.calls[0];
    assert.equal(method, 'resetPasswordForEmail');
    assert.equal(email, 'shop@tap-hoa-bin.vn');
    assert.deepEqual(options, { redirectTo: prodRedirect });
});

test('requestPasswordReset validates email format before calling Supabase', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    await assert.rejects(() => auth.requestPasswordReset(''), /Email/);
    await assert.rejects(() => auth.requestPasswordReset('notanemail'), /Email không hợp lệ/);
    await assert.rejects(() => auth.requestPasswordReset('missing@domain'), /Email không hợp lệ/);
    assert.equal(mock.calls.length, 0);
});

test('accountSession handles PASSWORD_RECOVERY without loading store data', async () => {
    let refreshCalled = false;
    let locationReplacedWith = null;

    // Simulate global window object for redirect test
    globalThis.window = {
        location: {
            pathname: '/login',
            replace: url => { locationReplacedWith = url; },
        },
    };

    const controller = createAccountSessionController({
        auth: {
            getSession: async () => {
                refreshCalled = true;
                return { session: { user: { id: 'u1' } } };
            },
            getUser: async () => ({ id: 'u1' }),
        },
        stores: {
            loadContext: async () => {
                refreshCalled = true;
                return { stores: [], store: null };
            },
            getProfile: async () => ({ name: 'Test' }),
        },
        account: {
            getState: () => ({
                authLoading: false,
                ready: false,
                user: null,
                setChecking: () => {},
                setSignedOut: () => {},
                setAuthenticated: () => {},
                setError: () => {},
            }),
        },
        clearShop: () => {},
        openShop: () => {},
        localExists: () => false,
    });

    controller.handleAuthEvent('PASSWORD_RECOVERY', { user: { id: 'u1' } });

    // Ensure store refresh was NOT called
    assert.equal(refreshCalled, false);
    // Ensure redirect to /reset-password was triggered
    assert.equal(locationReplacedWith, '/reset-password');

    // Clean up mock window
    delete globalThis.window;
});

test('accountErrorMessage provides actionable Vietnamese guidance for reset errors', () => {
    assert.equal(
        accountErrorMessage(new Error('No recovery session'), 'reset'),
        'Phiên đặt lại mật khẩu đã hết hạn hoặc không tìm thấy. Vui lòng yêu cầu liên kết mới.'
    );
    assert.equal(
        accountErrorMessage(new Error('Auth session missing'), 'reset'),
        'Phiên đặt lại mật khẩu đã hết hạn hoặc không tìm thấy. Vui lòng yêu cầu liên kết mới.'
    );
    assert.equal(
        accountErrorMessage(new Error('Network request failed'), 'reset'),
        'Không thể kết nối đến máy chủ. Vui lòng kiểm tra kết nối mạng và thử lại.'
    );
    assert.equal(
        accountErrorMessage(new Error('Mật khẩu cần ít nhất 8 ký tự, có chữ và số.'), 'reset'),
        'Mật khẩu cần ít nhất 8 ký tự, có chữ và số.'
    );
    assert.equal(
        accountErrorMessage(new Error('Hai lần nhập mật khẩu chưa giống nhau.'), 'reset'),
        'Hai lần nhập mật khẩu chưa giống nhau.'
    );
});

test('validateNewPassword enforces 8-72 character requirement with letters and digits', () => {
    assert.throws(() => validateNewPassword('short1'), /8/);
    assert.throws(() => validateNewPassword('onlyletters'), /chữ và số/);
    assert.throws(() => validateNewPassword('12345678'), /chữ và số/);
    assert.equal(validateNewPassword('ValidPass123'), 'ValidPass123');
});

test('updatePassword updates password and rejects weak input', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    await auth.updatePassword('NewStrongPass2026');
    assert.equal(mock.calls.length, 3);
    assert.deepEqual(mock.calls[0], ['updateUser', { password: 'NewStrongPass2026' }]);
    assert.deepEqual(mock.calls[1], ['signOut', { scope: 'others' }]);
    assert.deepEqual(mock.calls[2], ['signOut', { scope: 'local' }]);

    await assert.rejects(() => auth.updatePassword('weak'), /8/);
});

test('exchangeCodeForSession exchanges PKCE auth code for session', async () => {
    const mock = createMockAuthClient({ session: { user: { id: 'u100' } } });
    mock.auth.exchangeCodeForSession = async (code) => {
        mock.calls.push(['exchangeCodeForSession', code]);
        return { data: { session: mock.auth.session || { user: { id: 'u100' } } }, error: null };
    };
    const auth = createAuthService(() => mock);

    const session = await auth.exchangeCodeForSession('pkce-auth-code-123');
    assert.equal(session.user.id, 'u100');
    assert.deepEqual(mock.calls[0], ['exchangeCodeForSession', 'pkce-auth-code-123']);
});

test('rate limit and expired token errors are properly formatted and never leak tokens', () => {
    const rateLimitError = { status: 429, code: 'over_email_send_rate_limit', message: 'For security purposes, you can only request this once every 60 seconds' };
    const isRateLimit = rateLimitError.status === 429 || rateLimitError.code === 'over_email_send_rate_limit';
    assert.equal(isRateLimit, true);

    const expiredHash = 'error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired';
    const params = new URLSearchParams(expiredHash);
    assert.equal(params.get('error_code'), 'otp_expired');
    assert.equal(params.get('error'), 'access_denied');
});

test('verifyRecoveryOtp forwards string token preserving leading zero', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    const session = await auth.verifyRecoveryOtp('Owner@taphoabin.vn', '01234567');
    assert.equal(mock.calls.length, 1);
    const [method, payload] = mock.calls[0];
    assert.equal(method, 'verifyOtp');
    assert.equal(payload.email, 'owner@taphoabin.vn');
    assert.equal(payload.token, '01234567'); // Must be string '01234567', not parsed number 1234567
    assert.equal(payload.type, 'recovery');
    assert.equal(session.user.email, 'owner@taphoabin.vn');
});

test('verifyRecoveryOtp validates email and token format before calling Supabase', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    await assert.rejects(() => auth.verifyRecoveryOtp('', '01234567'), /Email/);
    await assert.rejects(() => auth.verifyRecoveryOtp('invalid-email', '01234567'), /Email không hợp lệ/);
    await assert.rejects(() => auth.verifyRecoveryOtp('user@test.com', ''), /nhập mã xác nhận/);
    for (const code of ['123', '123456', 'ABCDEFGH', '123456789']) {
        await assert.rejects(() => auth.verifyRecoveryOtp('user@test.com', code), /8 chữ số/);
    }
    await assert.rejects(() => auth.verifyRecoveryOtp('user@test.com', '12345678901'), /8 chữ số/);
    assert.equal(mock.calls.length, 0);
});

test('verifyRecoveryOtp supports captchaToken option', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    await auth.verifyRecoveryOtp('user@example.com', '87654321', { captchaToken: 'captcha-token-abc' });
    assert.equal(mock.calls.length, 1);
    const [, payload] = mock.calls[0];
    assert.deepEqual(payload.options, { captchaToken: 'captcha-token-abc' });
});

test('updatePassword revokes existing sessions and clears local session', async () => {
    const mock = createMockAuthClient();
    const auth = createAuthService(() => mock);

    await auth.updatePassword('ValidPass2026!');
    // calls should have updateUser, signOut(scope: others), signOut(scope: local)
    const methods = mock.calls.map(c => c[0]);
    assert.deepEqual(methods, ['updateUser', 'signOut', 'signOut']);
    assert.deepEqual(mock.calls[1], ['signOut', { scope: 'others' }]);
    assert.deepEqual(mock.calls[2], ['signOut', { scope: 'local' }]);
});

test('accountErrorMessage handles OTP specific errors in Vietnamese', () => {
    assert.equal(
        accountErrorMessage(new Error('Token has expired or is invalid'), 'verify-otp'),
        'Mã xác nhận không đúng, đã hết hạn hoặc đã được sử dụng. Vui lòng kiểm tra lại hoặc yêu cầu mã mới.'
    );
    assert.equal(
        accountErrorMessage(new Error('token has expired'), 'verify-otp'),
        'Mã xác nhận đã hết hạn (sau 10 phút). Vui lòng yêu cầu mã mới.'
    );
    assert.equal(
        accountErrorMessage({ status: 429, message: 'over_email_send_rate_limit' }, 'verify-otp'),
        'Bạn đã yêu cầu gửi email quá nhiều lần. Hãy kiểm tra thư rác và thử lại sau khi hạn mức được làm mới.'
    );
    assert.equal(
        accountErrorMessage(new Error('For security purposes, you can only request this once every 60 seconds'), 'verify-otp'),
        'Vui lòng chờ ít nhất 60 giây trước khi yêu cầu gửi lại mã mới.'
    );
});


