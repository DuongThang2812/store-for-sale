import { DataState } from './AdminData.jsx';
import { useAdminData } from '../hooks/useAdminData.js';
import { adminDate } from '../domain/display.js';

export function SystemHealthDetails({ data }) {
    return <section className="admin-panel panel system-check"><h2>Kết quả kiểm tra</h2>
        <dl>
            <div><dt>Dữ liệu cửa hàng</dt><dd>{data.database_ok === true ? 'Đã đọc được dữ liệu' : 'Chưa xác nhận'}</dd></div>
            <div><dt>Phiên đăng nhập</dt><dd>{data.auth_ok === true ? 'Đã xác minh' : 'Chưa xác nhận'}</dd></div>
            <div><dt>Dịch vụ xử lý yêu cầu</dt><dd>{data.edge_ok === true ? 'Đã phản hồi' : 'Chưa xác nhận'}</dd></div>
        </dl>
        <small>Kiểm tra lúc {adminDate(data.checked_at)}. Kết quả chỉ áp dụng cho lần kiểm tra này.</small>
    </section>;
}

export function AdminSystemHealth() {
    const state = useAdminData('system');
    return <DataState state={state}>{data => <SystemHealthDetails data={data}/>}</DataState>;
}
