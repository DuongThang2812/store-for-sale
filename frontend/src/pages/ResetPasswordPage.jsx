import { useEffect, useState } from 'react';
import { Link, useLocation, useSearchParams } from 'react-router-dom';
import { Store, ArrowRight, Eye, EyeOff, KeyRound, AlertTriangle, CheckCircle2, RefreshCw, ShieldCheck } from 'lucide-react';
import { motion } from 'motion/react';
import { authService } from '../services/authService.js';
import { accountErrorMessage } from '../services/authMessages.js';
import { accountSession } from '../services/accountSession.js';
import { useDocumentTitle } from '../hooks/useDocumentTitle.js';
import { validateNewPassword } from '../services/passwordPolicy.js';
import { OTP_CONFIG, isOtpRecoveryEnabled } from '../config/authRecoveryConfig.js';

export function ResetPasswordPage() {
    useDocumentTitle();
    const { state } = useLocation();
    const [searchParams] = useSearchParams();

    // States: 'checking' | 'otp_entry' | 'ready' | 'expired' | 'success'
    const [status, setStatus] = useState('checking');
    const [recoveryVerified, setRecoveryVerified] = useState(false);
    const [recoveryEmail, setRecoveryEmail] = useState(state?.recoveryEmail || searchParams.get('email') || '');

    // OTP form states
    const [otpEmail, setOtpEmail] = useState(state?.recoveryEmail || searchParams.get('email') || '');
    const [otpCode, setOtpCode] = useState('');
    const [otpBusy, setOtpBusy] = useState(false);
    const [otpMessage, setOtpMessage] = useState('');
    const [otpSent, setOtpSent] = useState(false);
    const [resendCooldown, setResendCooldown] = useState(() => state?.requestedAt
        ? Math.max(0, OTP_CONFIG.resendCooldownSeconds - Math.floor((Date.now() - state.requestedAt) / 1000)) : 0);

    // Password reset form states
    const [password, setPassword] = useState('');
    const [repeat, setRepeat] = useState('');
    const [show, setShow] = useState(false);
    const [busy, setBusy] = useState(false);
    const [message, setMessage] = useState('');

    // Handle resend cooldown countdown
    useEffect(() => {
        if (resendCooldown <= 0) return;
        const timer = setInterval(() => {
            setResendCooldown(prev => (prev <= 1 ? 0 : prev - 1));
        }, 1000);
        return () => clearInterval(timer);
    }, [resendCooldown]);

    // Handle initial link verification or fallback to OTP entry
    useEffect(() => {
        let active = true;

        async function verifyLinkOrRouteToOtp() {
            if (typeof window === 'undefined') return;

            const queryParams = new URLSearchParams(window.location.search);
            const hash = window.location.hash.startsWith('#')
                ? window.location.hash.slice(1)
                : window.location.hash;
            const hashParams = new URLSearchParams(hash);

            const errorCode = queryParams.get('error_code') || hashParams.get('error_code');
            const errorParam = queryParams.get('error') || hashParams.get('error');
            const errorDesc = queryParams.get('error_description') || hashParams.get('error_description');

            if (errorCode === 'otp_expired' || errorParam === 'access_denied' || (errorDesc && errorDesc.toLowerCase().includes('expired'))) {
                if (active) setStatus('expired');
                return;
            }

            const isExplicitOtpMode = queryParams.get('mode') === 'otp';
            const code = queryParams.get('code');
            const type = queryParams.get('type') || hashParams.get('type');
            const hasRecoverySignal = type === 'recovery' || Boolean(code);

            // If user explicitly navigated to OTP mode or there are NO recovery parameters in URL
            if (isExplicitOtpMode || !hasRecoverySignal) {
                if (active) setStatus(isOtpRecoveryEnabled() ? 'otp_entry' : 'request_link');
                return;
            }

            // Link recovery flow: exchange code or check session
            let session = await authService.getSession();
            if (!active) return;

            if (!session && code) {
                try {
                    session = await authService.exchangeCodeForSession(code);
                } catch {
                    for (let attempt = 0; attempt < 5; attempt++) {
                        await new Promise(resolve => setTimeout(resolve, 350));
                        session = await authService.getSession();
                        if (!active) return;
                        if (session) break;
                    }
                }
            }

            if (session?.user) {
                if (active) {
                    setRecoveryVerified(true);
                    setRecoveryEmail(session.user.email || '');
                    setStatus('ready');
                }
            } else {
                // Brief grace period for hash session processing
                await new Promise(resolve => setTimeout(resolve, 500));
                session = await authService.getSession();
                if (!active) return;
                if (session?.user) {
                    setRecoveryVerified(true);
                    setRecoveryEmail(session.user.email || '');
                    setStatus('ready');
                } else {
                    setStatus('expired');
                }
            }
        }

        const unsubscribe = authService.onAuthStateChange((event, session) => {
            if (!active) return;
            if (event === 'PASSWORD_RECOVERY') {
                setRecoveryVerified(true);
                if (session?.user?.email) setRecoveryEmail(session.user.email);
                setStatus('ready');
            }
        });

        void verifyLinkOrRouteToOtp();

        return () => {
            active = false;
            unsubscribe();
        };
    }, []);

    // Submit OTP verification
    async function submitOtp(event) {
        event.preventDefault();
        if (otpBusy) return;

        setOtpSent(false);
        const normalizedEmail = otpEmail.trim().toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) {
            setOtpMessage('Vui lòng nhập địa chỉ email hợp lệ.');
            return;
        }

        const token = String(otpCode ?? '').trim();
        if (!token) {
            setOtpMessage('Vui lòng nhập mã xác nhận OTP.');
            return;
        }
        if (!/^\d{8}$/.test(token)) {
            setOtpMessage('Mã xác nhận OTP phải gồm 8 chữ số.');
            return;
        }

        setOtpBusy(true);
        setOtpMessage('');

        try {
            const session = await authService.verifyRecoveryOtp(normalizedEmail, token);
            // Verify that the resulting session belongs to the requested email
            const sessionEmail = session?.user?.email?.toLowerCase();
            if (!sessionEmail || sessionEmail !== normalizedEmail) {
                throw new Error('Phiên xác thực không khớp với email yêu cầu.');
            }
            setRecoveryVerified(true);
            setRecoveryEmail(normalizedEmail);
            setStatus('ready');
        } catch (error) {
            setOtpMessage(accountErrorMessage(error, 'verify-otp'));
        } finally {
            setOtpBusy(false);
        }
    }

    // Resend OTP / Link
    async function handleResendOtp() {
        if (resendCooldown > 0 || otpBusy) return;
        setOtpSent(false);
        const normalizedEmail = otpEmail.trim().toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)) {
            setOtpMessage('Vui lòng nhập địa chỉ email hợp lệ để nhận mã.');
            return;
        }

        setOtpBusy(true);
        setOtpMessage('');

        try {
            await authService.requestPasswordReset(normalizedEmail, `${window.location.origin}/reset-password?mode=otp`);
            setResendCooldown(OTP_CONFIG.resendCooldownSeconds);
            setOtpSent(true);
            setOtpMessage('Nếu email tồn tại trong hệ thống, mã xác nhận mới đã được gửi.');
        } catch (error) {
            setOtpMessage(accountErrorMessage(error, 'reset'));
        } finally {
            setOtpBusy(false);
        }
    }

    // Submit new password
    async function submitNewPassword(event) {
        event.preventDefault();
        if (busy) return;

        // Security check: Must have completed recovery verification in this flow
        if (!recoveryVerified) {
            setStatus('otp_entry');
            setMessage('Vui lòng xác thực phiên khôi phục trước khi đổi mật khẩu.');
            return;
        }

        try {
            validateNewPassword(password);
        } catch (error) {
            setMessage(error.message);
            return;
        }

        if (password !== repeat) {
            setMessage('Hai lần nhập mật khẩu chưa giống nhau.');
            return;
        }

        setBusy(true);
        setMessage('');

        try {
            const session = await authService.getSession();
            if (!session?.user) {
                setStatus('expired');
                return;
            }
            // Verify email ownership if tracked
            if (recoveryEmail && session.user.email && session.user.email.toLowerCase() !== recoveryEmail.toLowerCase()) {
                throw new Error('Phiên xác thực không hợp lệ. Vui lòng thử lại.');
            }

            await authService.updatePassword(password);
            accountSession.signedOut();
            setRecoveryVerified(false);
            setStatus('success');
        } catch (error) {
            const msg = (error?.message || '').toLowerCase();
            if (msg.includes('session') || msg.includes('token') || msg.includes('jwt') || msg.includes('expired') || msg.includes('auth')) {
                setStatus('expired');
                return;
            }
            setMessage(accountErrorMessage(error, 'reset'));
        } finally {
            setPassword('');
            setRepeat('');
            setBusy(false);
        }
    }

    return (
        <main className="store-setup">
            <motion.section className="panel" initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }}>
                {status === 'checking' && (
                    <div style={{ textAlign: 'center', padding: '32px 0' }}>
                        <div className="session-logo-badge" style={{ margin: '0 auto 16px' }}>
                            <RefreshCw size={28} className="spin" />
                        </div>
                        <h2>Đang kiểm tra liên kết…</h2>
                        <p style={{ color: 'var(--muted)', fontSize: '14px', marginTop: '8px' }}>
                            Vui lòng chờ trong giây lát.
                        </p>
                    </div>
                )}

                {status === 'otp_entry' && (
                    <>
                        <div className="session-logo-badge" style={{ margin: '0 auto 16px' }}>
                            <KeyRound size={28} />
                        </div>
                        <h1>Xác thực mã OTP</h1>
                        <p style={{ color: 'var(--muted)', marginBottom: '20px' }}>
                            Nhập mã 8 chữ số trong email BIN POS. Mã có hiệu lực 10 phút. Nếu chưa thấy, hãy kiểm tra mục Thư rác.
                        </p>

                        <form onSubmit={submitOtp}>
                            <label className="field">
                                <span>Email tài khoản</span>
                                <div className="password-field">
                                    <input
                                        required
                                        type="email"
                                        autoComplete="email"
                                        value={otpEmail}
                                        onChange={e => setOtpEmail(e.target.value)}
                                        placeholder="ten@example.com"
                                    />
                                </div>
                            </label>

                            <label className="field">
                                <span>Mã xác nhận OTP (8 chữ số)</span>
                                <div className="password-field">
                                    <input
                                        required
                                        type="text"
                                        inputMode="numeric"
                                        autoComplete="one-time-code"
                                        value={otpCode}
                                        onChange={e => setOtpCode(e.target.value)}
                                        placeholder="Ví dụ: 01234567"
                                        maxLength={8} pattern="[0-9]{8}"
                                    />
                                </div>
                            </label>

                            {otpMessage && (
                                <p className={otpSent ? 'hint' : 'error'} role={otpSent ? 'status' : 'alert'} style={{ marginTop: '8px' }}>
                                    {otpMessage}
                                </p>
                            )}

                            <button className="button primary full" disabled={otpBusy} style={{ marginTop: '16px' }}>
                                {otpBusy ? 'Đang xác thực…' : 'Xác thực mã OTP'} <ArrowRight size={18} />
                            </button>

                            <div style={{ display: 'flex', flexWrap: 'wrap', gap: '8px', justifyContent: 'space-between', alignItems: 'center', marginTop: '16px' }}>
                                <button
                                    type="button"
                                    className="text-link"
                                    disabled={resendCooldown > 0 || otpBusy}
                                    onClick={handleResendOtp}
                                    style={{ fontSize: '13px', background: 'none', border: 'none', cursor: resendCooldown > 0 ? 'default' : 'pointer' }}
                                >
                                    {resendCooldown > 0 ? `Gửi lại mã sau ${resendCooldown}s` : 'Gửi lại mã OTP'}
                                </button>
                                <Link to="/login" className="text-link" style={{ fontSize: '13px' }}>
                                    Quay lại đăng nhập
                                </Link>
                            </div>
                        </form>
                    </>
                )}

                {status === 'request_link' && <section>
                    <h1>Đặt lại mật khẩu bằng email</h1>
                    <p>BIN POS đang dùng liên kết qua email. Hãy mở liên kết mới nhất trong cùng trình duyệt đã gửi yêu cầu.</p>
                    <Link className="button primary full" to="/login?mode=forgot">Yêu cầu liên kết</Link>
                    <Link className="button secondary full" to="/login">Quay lại đăng nhập</Link>
                </section>}
                {status === 'expired' && (
                    <div style={{ textAlign: 'center' }}>
                        <div className="session-logo-badge" style={{ background: '#fef2f2', color: '#dc2626', margin: '0 auto 16px' }}>
                            <AlertTriangle size={32} />
                        </div>
                        <h1>Liên kết hoặc mã đã hết hạn</h1>
                        <p style={{ color: 'var(--muted)', margin: '12px 0 24px', lineHeight: 1.5 }}>
                            Liên kết hoặc mã xác thực này đã hết hạn, đã qua sử dụng hoặc không hợp lệ. Vui lòng gửi yêu cầu mới để nhận email hướng dẫn.
                        </p>
                        <div style={{ display: 'flex', gap: '12px', flexDirection: 'column' }}>
                            {isOtpRecoveryEnabled() && <button
                                type="button"
                                className="button primary full"
                                onClick={() => {
                                    setStatus('otp_entry');
                                    setOtpMessage('');
                                }}
                            >
                                <KeyRound size={18} /> Nhập mã xác nhận OTP
                            </button>}
                            <Link to="/login?mode=forgot" className="button secondary full">
                                Yêu cầu liên kết mới <ArrowRight size={18} />
                            </Link>
                        </div>
                        <div style={{ marginTop: '16px' }}>
                            <Link to="/login" className="text-link" style={{ fontSize: '14px' }}>
                                Quay lại trang đăng nhập
                            </Link>
                        </div>
                    </div>
                )}

                {status === 'success' && (
                    <div style={{ textAlign: 'center' }}>
                        <div className="session-logo-badge" style={{ background: '#ecfdf5', color: '#059669', margin: '0 auto 16px' }}>
                            <CheckCircle2 size={32} />
                        </div>
                        <h1>Đặt lại mật khẩu thành công!</h1>
                        <p style={{ color: 'var(--muted)', margin: '12px 0 24px', lineHeight: 1.5 }}>
                            Mật khẩu của bạn đã được cập nhật thành công. Vui lòng đăng nhập lại bằng mật khẩu mới để tiếp tục.
                        </p>
                        <Link to="/login" className="button primary full">
                            Đăng nhập ngay <ArrowRight size={18} />
                        </Link>
                    </div>
                )}

                {status === 'ready' && (
                    <>
                        <div className="session-logo-badge" style={{ margin: '0 auto 16px' }}>
                            <ShieldCheck size={28} />
                        </div>
                        <h1>Đặt mật khẩu mới</h1>
                        <p style={{ color: 'var(--muted)', marginBottom: '8px' }}>
                            {recoveryEmail ? `Tài khoản: ${recoveryEmail}` : 'Nhập mật khẩu mới cho tài khoản của bạn.'}
                        </p>
                        <p style={{ fontSize: '13px', color: 'var(--muted)', marginBottom: '16px' }}>
                            Mật khẩu cần 8–72 ký tự, gồm cả chữ và số.
                        </p>

                        <form onSubmit={submitNewPassword}>
                            <label className="field">
                                <span>Mật khẩu mới</span>
                                <div className="password-field">
                                    <input
                                        required
                                        type={show ? 'text' : 'password'}
                                        minLength={8}
                                        maxLength={72}
                                        autoComplete="new-password"
                                        value={password}
                                        onChange={event => setPassword(event.target.value)}
                                        placeholder="Ít nhất 8 ký tự, có chữ và số"
                                    />
                                    <button
                                        type="button"
                                        className="icon-button"
                                        aria-label={show ? 'Ẩn mật khẩu' : 'Hiện mật khẩu'}
                                        onClick={() => setShow(!show)}
                                    >
                                        {show ? <EyeOff size={20} /> : <Eye size={20} />}
                                    </button>
                                </div>
                            </label>

                            <label className="field">
                                <span>Nhập lại mật khẩu</span>
                                <div className="password-field">
                                    <input
                                        required
                                        type={show ? 'text' : 'password'}
                                        minLength={8}
                                        maxLength={72}
                                        autoComplete="new-password"
                                        value={repeat}
                                        onChange={event => setRepeat(event.target.value)}
                                        placeholder="Nhập lại mật khẩu mới"
                                    />
                                </div>
                            </label>

                            {message && <p className="error" role="alert">{message}</p>}

                            <button className="button primary full" disabled={busy}>
                                {busy ? 'Đang lưu…' : 'Lưu mật khẩu mới'} <ArrowRight size={18} />
                            </button>
                        </form>
                    </>
                )}

                <div className="sidebar-signoff" style={{ marginTop: '24px' }}>
                    <Store size={15}/> Bảo mật tài khoản BIN
                </div>
            </motion.section>
        </main>
    );
}
