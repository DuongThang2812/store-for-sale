import { useAdminData } from '../hooks/useAdminData.js';
import { DataState, Heading, Metric } from '../components/AdminData.jsx';
import { adminDate as date, adminInteger as integer } from '../domain/display.js';
export { AdminShopsPage, AdminUsersPage, AdminAdminsPage, AdminSecurityPage, AdminAuditPage } from './AdminListPages.jsx';
import { useState } from 'react';
import { authService } from '../../services/authService.js';
import { accountSession } from '../../services/accountSession.js';
import { useAccountStore } from '../../stores/useAccountStore.js';
import { AdminSystemHealth, SystemHealthDetails } from '../components/AdminSystemHealth.jsx';
import { StaggerContainer } from '../../components/motion/MotionPrimitives.jsx';

export function AdminDashboardPage() {
    const state = useAdminData('dashboard');
    return <><Heading title="Tổng quan nền tảng" text="Theo dõi cửa hàng, tài khoản và quyền truy cập."/>
        <DataState state={state}>{data => <><StaggerContainer className="admin-metrics">
            <Metric label="Tổng cửa hàng" value={data.total_shops}/><Metric label="Đang hoạt động" value={data.active_shops}/>
            <Metric label="Tạm khóa" value={data.suspended_shops}/><Metric label="Tài khoản" value={data.total_users}/>
            <Metric label="Admin hoạt động" value={data.active_admins}/></StaggerContainer>
            <div className="admin-two-columns"><section className="admin-panel panel"><h2>7 ngày gần đây</h2>
                <p>Cửa hàng mới: <b>{integer(data.new_shops_7d)}</b></p><p>Tài khoản mới: <b>{integer(data.new_users_7d)}</b></p>
                <p>Bán lẻ đa ngành: <b>{integer(data.grocery_shops)}</b> · Trái cây: <b>{integer(data.fruit_shops)}</b></p></section>
                <section className="admin-panel panel"><h2>Hoạt động Admin gần đây</h2>{data.recent_actions.length ? data.recent_actions.map(item =>
                    <p key={item.id}><b>{item.action}</b> · {date(item.created_at)}</p>) : <p>Chưa có thao tác.</p>}</section></div>
            <section className="admin-panel panel"><h2>Sự kiện bảo mật gần đây</h2>{data.recent_security_events.length ? data.recent_security_events.map(item =>
                <p key={item.id}>{item.event_type} · {date(item.created_at)}</p>) : <p>Chưa có sự kiện được hệ thống ghi nhận.</p>}</section>
        </>}</DataState><AdminSystemHealth/></>;
}

export { AdminShopDetailPage, AdminUserDetailPage } from './AdminDetailPages.jsx';

export function AdminSystemPage() {
    const state = useAdminData('system');
    return <><Heading title="Tình trạng hệ thống" text="Kết quả phản ánh tình trạng hệ thống tại thời điểm kiểm tra."/>
        <DataState state={state}>{data => <><StaggerContainer className="admin-metrics"><Metric label="Cửa hàng" value={data.total_shops}/>
            <Metric label="Tài khoản" value={data.total_users}/><Metric label="Sản phẩm" value={data.total_products}/>
            <Metric label="Bản ghi bán hàng" value={data.total_sales_records}/></StaggerContainer>
            <SystemHealthDetails data={data}/></>}</DataState></>;
}

export function AdminSettingsPage() {
    const [failed, setFailed] = useState(false);
    const profile = useAccountStore(s => s.profile); const [busy, setBusy] = useState(false);
    return <><Heading title="Cài đặt quản trị" text="Thông tin phiên và bảo vệ tài khoản."/>
        <section className="admin-panel panel admin-profile"><h2>Tài khoản quản trị</h2><p>{profile?.name || 'Quản trị viên'}</p>
            <p>Để quản trị BIN POS, bạn cần đăng nhập và nhập mã từ ứng dụng xác thực. Nếu mất điện thoại, hãy dùng bản sao khôi phục của ứng dụng xác thực.</p>
            {failed && <p role="alert">Chưa xác nhận được việc đăng xuất. Kiểm tra kết nối rồi thử lại.</p>}
            <button className="button secondary" disabled={busy} onClick={async () => {
                setBusy(true); setFailed(false); try { await authService.signOut(); accountSession.signedOut(); window.location.assign('/login'); }
                catch { setFailed(true); } finally { setBusy(false); }
            }}>{busy ? 'Đang đăng xuất…' : 'Đăng xuất'}</button></section></>;
}
