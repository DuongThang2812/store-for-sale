import { useState } from 'react';
import { drawerSnapshot, recordEntry } from '../services/drawerService';
import { formatCurrency } from '../utils/formatters';

const labels = { open:'Mở ca', income:'Thu khác', expense:'Chi phí', close:'Chốt ca' };

export function DrawerPanel({ storeId, command }) {
    const [data,setData] = useState(null);
    const [busy,setBusy] = useState(false);
    const [error,setError] = useState('');
    const [kind,setKind] = useState('open');
    const [amount,setAmount] = useState('');
    const [note,setNote] = useState('');
    const open = data?.last?.kind === 'open';
    async function load() {
        const next = await drawerSnapshot(storeId);
        setData(next);
        setKind(next.last?.kind === 'open' ? 'expense' : 'open');
        setAmount('');
        setNote('');
    }
    async function run(event) {
        event?.preventDefault();
        if (busy) return;
        const entry = { shift:open ? data.last.shift_id : null, kind, amount:Number(amount), note:note.trim() };
        if (event && !window.confirm(labels[kind] + ' với số tiền ' + formatCurrency(entry.amount) + '?')) return;
        setBusy(true);
        setError('');
        try {
            if (!event) await load();
            else await command(storeId,'drawer',entry,id => recordEntry(storeId,id,entry),load);
        } catch {
            setData(null);
            setError('Chưa xác nhận được sổ quỹ. Tải lại và đối chiếu trước khi ghi tiếp.');
        } finally { setBusy(false); }
    }
    const { drawer,report } = data ?? {};
    return <section className="panel cash-session" aria-busy={busy}>
        <h2>Ca bán hàng và sổ quỹ</h2>
        <button className="button secondary" disabled={busy} onClick={() => run()}>{busy ? 'Đang xử lý…' : data ? 'Tải lại' : 'Xem sổ quỹ'}</button>
        {error && <p role="alert" className="error">{error}</p>}
        {data && <>
            <p>Doanh thu hôm nay <b>{formatCurrency(report.revenue)}</b></p>
            <p>Lợi nhuận ước tính <b>{report.estimated_profit == null ? 'Thiếu giá vốn' : formatCurrency(report.estimated_profit)}</b></p>
            {drawer && <>
                <h3>{open ? 'Ca đang mở' : 'Ca vừa chốt'}</h3>
                <p>Tiền dự kiến trước khi hoàn hàng {formatCurrency(drawer.expected_before_refunds)}</p>
                {drawer.refunds_all_methods > 0 && <p>Đã hoàn {formatCurrency(drawer.refunds_all_methods)}. Kiểm tra riêng phần hoàn bằng tiền mặt.</p>}
                {drawer.counted != null && <p>Thực đếm {formatCurrency(drawer.counted)}</p>}
                {drawer.difference != null && <p>Chênh lệch {formatCurrency(drawer.difference)}</p>}
            </>}
            <form onSubmit={run}>
                <fieldset disabled={busy}><legend>{labels[kind]}</legend>
                    {open && <label className="field">Thao tác<select value={kind} onChange={e => {
                        setKind(e.target.value); setAmount(''); setNote('');
                    }}>{['expense','income','close'].map(k => <option key={k} value={k}>{labels[k]}</option>)}</select></label>}
                    <label className="field">{!open ? 'Tiền đầu ca' : kind==='close' ? 'Tiền thực đếm' : 'Số tiền'} (đ)
                        <input type="number" inputMode="numeric" required min={['expense','income'].includes(kind) ? 1 : 0} max="999999999999"
                            value={amount} onChange={e => setAmount(e.target.value)}/></label>
                    <label className="field">Ghi chú<input maxLength={300} required={['expense','income'].includes(kind)}
                        value={note} onChange={e => setNote(e.target.value)}/></label>
                    <p className="muted">Chỉ ghi thu chi ngoài bán hàng và thu nợ. Tiền nhập hàng đã tính vào giá vốn, không ghi lại là chi phí.</p>
                    <button className="button primary full">{busy ? 'Đang xử lý…' : labels[kind]}</button>
                </fieldset>
            </form>
        </>}
    </section>;
}
