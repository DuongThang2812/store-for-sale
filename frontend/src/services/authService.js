import { getSupabaseClient } from '../lib/supabase.js';
import { requiredText, unwrap } from './serviceUtils.js';
import { validateNewPassword } from './passwordPolicy.js';

/** Inject a client for tests. Creating the service does not initialize Supabase. */
export function createAuthService(clientProvider = getSupabaseClient) {
    const auth = () => clientProvider().auth;
    const credentials = ({ email, password }) => {
        const normalized = requiredText(email, 'Email').toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalized)) throw new Error('Email không hợp lệ.');
        if (typeof password !== 'string' || password.length === 0) throw new Error('Vui lòng nhập mật khẩu.');
        return { email: normalized, password }; // Passwords must never be trimmed.
    };
    return Object.freeze({
        async signUp({ email, password, name, emailRedirectTo }) {
            validateNewPassword(password);
            const options = { data: { name: requiredText(name, 'Tên hiển thị') } };
            if (emailRedirectTo) options.emailRedirectTo = emailRedirectTo;
            const data = await unwrap(auth().signUp({ ...credentials({ email, password }), options }));
            return { ...data, requiresEmailConfirmation: !data.session };
        },
        async signIn(input) {
            return unwrap(auth().signInWithPassword(credentials(input)));
        },
        async signInWithGoogle(options = {}) {
            const origin = typeof window !== 'undefined' && window.location?.origin ? window.location.origin : '';
            const redirectTo = options.redirectTo || `${origin}/auth/callback`;
            const { redirectTo: _ignored, ...extraOptions } = options;
            return unwrap(auth().signInWithOAuth({
                provider: 'google',
                options: {
                    redirectTo,
                    ...extraOptions,
                },
            }));
        },
        async getSession() {
            // For UI/session lifecycle only. Authorization is enforced by RLS/RPC.
            return (await unwrap(auth().getSession())).session;
        },
        async exchangeCodeForSession(code) {
            const { data, error } = await auth().exchangeCodeForSession(code);
            if (error) throw error;
            return data.session;
        },
        async getUser() {
            const { data, error } = await auth().getUser();
            if (error?.name === 'AuthSessionMissingError') return null;
            if (error) throw error;
            return data.user;
        },
        async refreshSession() {
            return (await unwrap(auth().refreshSession())).session;
        },
        async revokeOtherSessions() {
            await unwrap(auth().signOut({ scope: 'others' }));
        },
        async signOut() {
            // Ends this browser session; local business data is cleared from memory separately.
            await unwrap(auth().signOut({ scope: 'local' }));
        },
        async requestPasswordReset(email, optionsOrRedirectTo) {
            const normalized = requiredText(email, 'Email').toLowerCase();
            if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalized)) throw new Error('Email không hợp lệ.');
            const origin = typeof window !== 'undefined' && window.location?.origin ? window.location.origin : '';
            const opts = typeof optionsOrRedirectTo === 'string'
                ? { redirectTo: optionsOrRedirectTo }
                : (optionsOrRedirectTo || {});
            const targetRedirectTo = opts.redirectTo || (origin ? `${origin}/reset-password` : undefined);
            const callOptions = {};
            if (targetRedirectTo) callOptions.redirectTo = targetRedirectTo;
            if (opts.captchaToken) callOptions.captchaToken = opts.captchaToken;
            await unwrap(auth().resetPasswordForEmail(
                normalized,
                Object.keys(callOptions).length ? callOptions : undefined
            ));
        },
        async verifyRecoveryOtp(email, token, options = {}) {
            const normalizedEmail = requiredText(email, 'Email').toLowerCase();
            if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) throw new Error('Email không hợp lệ.');
            const normalizedToken = String(token ?? '').trim();
            if (!normalizedToken) throw new Error('Vui lòng nhập mã xác nhận OTP.');
            if (normalizedToken.length < 6 || normalizedToken.length > 10) {
                throw new Error('Mã xác nhận OTP phải gồm 6–8 chữ số.');
            }
            const verifyPayload = {
                email: normalizedEmail,
                token: normalizedToken,
                type: 'recovery',
            };
            if (options.captchaToken) {
                verifyPayload.options = { captchaToken: options.captchaToken };
            }
            const { data, error } = await auth().verifyOtp(verifyPayload);
            if (error) throw error;
            return data.session;
        },
        async updatePassword(password) {
            await unwrap(auth().updateUser({ password: validateNewPassword(password) }));
            try {
                await auth().signOut({ scope: 'others' });
            } catch {
                // Fallback for providers/environments where others scope is not supported
            }
            try {
                await auth().signOut({ scope: 'local' });
            } catch {
                // Fallback
            }
        },
        onAuthStateChange(callback) {
            // Keep the callback synchronous: enqueue further Supabase work outside it.
            const { data } = auth().onAuthStateChange((event, session) => { callback(event, session); });
            return () => data.subscription.unsubscribe();
        },
    });
}

export const authService = createAuthService();
export const signInWithGoogle = (options) => authService.signInWithGoogle(options);
