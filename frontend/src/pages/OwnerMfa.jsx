import { useState } from 'react';
import { getSupabaseClient } from '../lib/supabase';
import { unwrap } from '../services/serviceUtils';

export function OwnerMfa() {
    const [factor,setFactor] = useState(null);
    const [message,setMessage] = useState('');
    const [busy,setBusy] = useState(false);
    async function start() {
        setBusy(true);
        try {
            const mfa = getSupabaseClient().auth.mfa;
            const { totp } = await unwrap(mfa.listFactors());
            const current = totp[0] ?? await unwrap(mfa.enroll({ factorType:'totp' }));
            setFactor(current);
            setMessage('');
        } catch { setMessage('Chưa mở được xác thực. Hãy đăng nhập lại và thử lại.'); }
        finally { setBusy(false); }
    }
    async function verify(event) {
        event.preventDefault();
        const code = new FormData(event.currentTarget).get('code');
        setBusy(true);
        try {
            await unwrap(getSupabaseClient().auth.mfa.challengeAndVerify({ factorId:factor.id,code }));
            setFactor(null);
            setMessage('Đã xác thực hai bước cho phiên này.');
        } catch { setMessage('Chưa xác nhận được. Hãy thử mã mới.'); }
        finally { setBusy(false); }
    }
    return <section className="panel owner-verification">
        <h2>Xác thực khi ghi sổ</h2>
        <p>Khi đã đăng ký, bạn cần mã từ ứng dụng xác thực để ghi sổ quỹ hoặc công nợ nhà cung cấp trong mỗi phiên mới. Giữ bản sao khôi phục trong ứng dụng xác thực trước khi đổi máy.</p>
        {!factor ? <button className="button secondary" disabled={busy} onClick={start}>{busy ? 'Đang mở xác thực…' : 'Thiết lập hoặc xác thực'}</button> :
            <form onSubmit={verify}>
                {factor.totp?.qr_code && <><p>Quét mã bằng ứng dụng xác thực. Không chia sẻ mã QR này.</p>
                    <img width="200" src={factor.totp.qr_code} alt="QR xác thực hai bước"/></>}
                <label className="field">Mã 6 số từ ứng dụng xác thực<input autoFocus name="code" maxLength={6} inputMode="numeric" pattern="[0-9]{6}" required autoComplete="one-time-code"/></label>
                <button className="button primary" disabled={busy}>{busy ? 'Đang kiểm tra mã…' : 'Xác nhận'}</button>
                <button type="button" className="button secondary" disabled={busy} onClick={() => setFactor(null)}>Đóng</button>
            </form>}
        <p role="status" aria-atomic="true">{message}</p>
    </section>;
}
