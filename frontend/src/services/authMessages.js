/** Keep provider and database diagnostics out of account-facing UI. */
export function accountErrorMessage(error, action = 'login') {
    if (error?.message === 'Email không hợp lệ.' || error?.message === 'Vui lòng nhập mật khẩu.' || error?.message === 'Mật khẩu cần ít nhất 8 ký tự, có chữ và số.') return error.message;
    if (error?.message?.startsWith('Mã xác thực không hợp lệ') || error?.message?.startsWith('Không tìm thấy phiên') || error?.message?.startsWith('Bạn đã hủy') || error?.message?.startsWith('Không thể xác thực')) {
        return error.message;
    }
    if (action === 'oauth') {
        const msg = (error?.message || '').toLowerCase();
        if (msg.includes('network') || msg.includes('fetch') || msg.includes('timeout')) {
            return 'Không thể kết nối đến máy chủ xác thực. Vui lòng kiểm tra kết nối mạng và thử lại.';
        }
        if (msg.includes('already exists') || msg.includes('registered')) {
            return 'Email này đã được dùng cho tài khoản khác. Vui lòng đăng nhập bằng email và mật khẩu.';
        }
        return 'Đăng nhập bằng Google không thành công. Vui lòng thử lại.';
    }
    if (action === 'login') return 'Email hoặc mật khẩu không đúng, hoặc chưa xác nhận email. Vui lòng thử lại.';
    if (action === 'signup') return 'Chưa tạo được tài khoản. Vui lòng kiểm tra thông tin và thử lại.';
    if (action === 'reset' || action === 'verify-otp') {
        const msg = (error?.message || '').toLowerCase();
        if (msg.includes('mật khẩu') || msg.includes('password')) return error.message;
        if (error?.status === 429 || msg.includes('over_email_send_rate_limit') || (msg.includes('rate') && msg.includes('limit'))) {
            return 'Bạn đã yêu cầu gửi email quá nhiều lần. Hãy kiểm tra thư rác và thử lại sau khi hạn mức được làm mới.';
        }
        if (msg.includes('60 seconds') || msg.includes('cooldown') || msg.includes('seconds')) {
            return 'Vui lòng chờ ít nhất 60 giây trước khi yêu cầu gửi lại mã mới.';
        }
        if (msg.includes('invalid') || msg.includes('không đúng') || msg.includes('chữ số') || msg.includes('nhập mã')) {
            return error.message?.includes('Mã xác nhận') ? error.message : 'Mã xác nhận không đúng, đã hết hạn hoặc đã được sử dụng. Vui lòng kiểm tra lại hoặc yêu cầu mã mới.';
        }
        if (msg.includes('expired')) {
            return 'Mã xác nhận đã hết hạn (sau 10 phút). Vui lòng yêu cầu mã mới.';
        }
        if (msg.includes('session') || msg.includes('recovery') || msg.includes('phiên')) {
            return 'Phiên đặt lại mật khẩu đã hết hạn hoặc không tìm thấy. Vui lòng yêu cầu liên kết mới.';
        }
        if (msg.includes('network') || msg.includes('fetch') || msg.includes('timeout')) {
            return 'Không thể kết nối đến máy chủ. Vui lòng kiểm tra kết nối mạng và thử lại.';
        }
        return action === 'verify-otp'
            ? 'Xác thực mã không thành công. Vui lòng thử lại.'
            : 'Chưa thực hiện được yêu cầu đặt lại mật khẩu. Vui lòng thử lại sau.';
    }
    return 'Chưa kết nối được với cửa hàng. Vui lòng thử lại.';
}
