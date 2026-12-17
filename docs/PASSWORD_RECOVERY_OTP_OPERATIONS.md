# Hướng dẫn Vận hành & Cấu hình Khôi phục Mật khẩu bằng OTP (Tạp hóa BIN)

Tài liệu này hướng dẫn chi tiết về cấu hình, kiến trúc bảo mật, quản lý tính năng (feature flag) và quy trình vận hành cho luồng khôi phục mật khẩu bằng OTP 8 chữ số dùng chung trên **React Web** và **Flutter Android**.

---

## 1. Kiến trúc & Nguyên tắc Bảo mật

```
+-----------------------------------------------------------------------------------+
|                                  CLIENT LAYER                                     |
|  [React Web: /reset-password]                [Flutter Android: PasswordRecovery]  |
|         |                                                      |                  |
|         +---------------------------+--------------------------+                  |
|                                     |                                             |
+-------------------------------------|---------------------------------------------+
                                      | 1. resetPasswordForEmail(email)
                                      v
+-----------------------------------------------------------------------------------+
|                              SUPABASE AUTH (SERVER)                               |
|  - Nơi duy nhất tạo, lưu thời hạn (10 phút) và xác minh OTP.                      |
|  - Rate limit máy chủ: Tối thiểu 60s giữa 2 lần gửi (trả về HTTP 429 nếu vi phạm).|
|  - Tuyệt đối không sinh mã OTP ở client hay Edge Function.                        |
|  - Tuyệt đối không lưu mã OTP trong localStorage/SharedPreferences.               |
|                                     |                                             |
|                                     | 2. Gửi thư qua Custom SMTP                  |
|                                     v                                             |
|                            [Google Gmail SMTP]                                    |
|                      (duongnguyendinhthang@gmail.com)                             |
|                                     |                                             |
|                                     | 3. Chuyển phát email chứa {{ .Token }}     |
|                                     v                                             |
|                             [Hòm thư người dùng]                                  |
+-----------------------------------------------------------------------------------+
                                      |
                                      | 4. Nhập email & OTP dạng chuỗi (giữ số 0)
                                      v
+-----------------------------------------------------------------------------------+
|                        XÁC MINH & CẬP NHẬT MẬT KHẨU                               |
|  5. verifyOtp({ email, token, type: 'recovery' }) -> Nhận recovery session.       |
|  6. Kiểm tra phiên: Chỉ phiên thuộc đúng email yêu cầu mới được mở form.          |
|  7. updateUser({ password }) -> Đặt mật khẩu mới (8-72 ký tự, gồm cả chữ và số).  |
|  8. Thu hồi phiên cũ (signOut({ scope: 'others' })), đăng xuất và yêu cầu login.  |
+-----------------------------------------------------------------------------------+
```

### Các nguyên tắc cốt lõi:
1. **Bảo toàn số 0 ở đầu**: Mã OTP được nhập và gửi dưới dạng `String` (ví dụ: `'01234567'`), tuyệt đối không ép sang kiểu số nguyên (`parseInt`/`int.parse`) để tránh làm mất các số 0 đứng trước.
2. **Không phân biệt email tồn tại**: Khi yêu cầu gửi mã, thông báo trả về luôn chung chung (*"Nếu email tồn tại trong hệ thống, hướng dẫn và mã xác nhận OTP sẽ được gửi"*), chống dò quét tài khoản (user enumeration).
3. **Session Guard nghiêm ngặt**:
   - Một phiên đăng nhập thông thường hoặc kết quả `getSession()` đơn thuần không phải là bằng chứng recovery.
   - Form đặt mật khẩu mới chỉ hiển thị sau khi `verifyOtp` thành công và email trong session khớp với email yêu cầu.
4. **Thu hồi phiên cũ**: Sau khi `updateUser`, ứng dụng gọi lệnh hủy phiên trên các thiết bị khác (`SignOutScope.others`), sau đó đăng xuất phiên hiện tại và yêu cầu người dùng đăng nhập lại từ đầu.

---

## 2. Các thiết lập Supabase & Gmail cần thực hiện

Chủ dự án thực hiện các bước cấu hình sau trên **Supabase Dashboard** và tài khoản **Google**:

### A. Tạo Google App Password cho Gmail SMTP
1. Đăng nhập vào tài khoản Google: `duongnguyendinhthang@gmail.com`.
2. Bật **Xác minh 2 bước** (2-Step Verification) nếu chưa bật: [myaccount.google.com/security](https://myaccount.google.com/security).
3. Truy cập mục **Mật khẩu ứng dụng** (App Passwords): [myaccount.google.com/apppasswords](https://myaccount.google.com/apppasswords).
4. Đặt tên ứng dụng (ví dụ: `Supabase Tap Hoa BIN`) và nhấn **Tạo** (Create).
5. Sao chép chuỗi mật khẩu 16 chữ số được cấp.
   > [!CAUTION]
   > - **Tuyệt đối không** dùng mật khẩu đăng nhập Gmail thông thường.
   > - **Tuyệt đối không** chia sẻ App Password vào chat hoặc commit vào mã nguồn.
   > - **Lưu ý rủi ro**: Gmail cá nhân có hạn mức gửi thư (khoảng 500 thư/ngày) và địa chỉ email người gửi sẽ hiển thị công khai tới người nhận. Về lâu dài khi scale production, khuyến nghị chuyển sang dịch vụ SMTP chuyên dụng (như Resend, SendGrid, Amazon SES).

### B. Cấu hình Custom SMTP trên Supabase
1. Vào Supabase Dashboard $\to$ Chọn project `Tạp hóa BIN`.
2. Mở **Project Settings** $\to$ **Authentication** $\to$ Cuộn xuống mục **SMTP Settings**.
3. Bật công tắc **Enable Custom SMTP**.
4. Điền các thông số:
   - **Sender email**: `duongnguyendinhthang@gmail.com`
   - **Sender name**: `Tạp hóa BIN`
   - **Host**: `smtp.gmail.com`
   - **Port**: `587`
   - **Username**: `duongnguyendinhthang@gmail.com`
   - **Password**: *[Dán Google App Password 16 chữ số vừa tạo ở Bước A]*
5. Nhấn **Save** để lưu cấu hình.

### C. Cấu hình Email Template cho Khôi phục Mật khẩu (Reset Password)
1. Vào **Authentication** $\to$ **Email Templates** $\to$ Chọn thẻ **Reset Password**.
2. **Subject**: `[Tạp hóa BIN] Mã xác nhận đặt lại mật khẩu: {{ .Token }}`
3. **Body (HTML)**:
```html
<h2>Khôi phục mật khẩu - Tạp hóa BIN</h2>
<p>Xin chào,</p>
<p>Bạn nhận được email này vì đã yêu cầu đặt lại mật khẩu cho tài khoản tại <strong>Tạp hóa BIN</strong>.</p>
<div style="background-color: #f1f5f9; padding: 16px; border-radius: 8px; text-align: center; margin: 20px 0;">
  <p style="font-size: 13px; color: #64748b; margin: 0 0 8px;">Mã xác nhận OTP của bạn là:</p>
  <span style="font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #059669; font-family: monospace;">{{ .Token }}</span>
  <p style="font-size: 12px; color: #94a3b8; margin: 8px 0 0;">Mã có hiệu lực trong vòng 10 phút. Không chia sẻ mã này cho bất kỳ ai.</p>
</div>
<p>Nếu bạn đang sử dụng trình duyệt web, bạn có thể nhập mã trực tiếp tại:</p>
<p><a href="{{ .SiteURL }}/reset-password?mode=otp" style="color: #059669; font-weight: 600;">Trang xác thực mã OTP Tạp hóa BIN</a></p>
<p style="font-size: 12px; color: #94a3b8; margin-top: 24px;">Nếu bạn không yêu cầu đặt lại mật khẩu, vui lòng bỏ qua email này. Tài khoản của bạn vẫn được an toàn.</p>
```
4. Nhấn **Save changes**.

### D. Cấu hình Độ dài OTP, Thời hạn & Rate Limits
1. Vào **Authentication** $\to$ **Providers** $\to$ Chọn **Email**:
   - **OTP length**: Chọn hoặc nhập `8` chữ số.
   - **OTP expiry**: Đặt thành `600` giây (10 phút).
2. Vào **Authentication** $\to$ **Rate Limits**:
   - **Email Rate Limit**: Giữ mặc định `60 seconds` (không hạ xuống dưới 60s để tránh spam và chống cạn kiệt quota Gmail).
   - Tuyệt đối không bật tùy chọn nới lỏng bảo mật hoặc tắt xác nhận email.

### E. Tích hợp CAPTCHA (Bot Protection)
1. Để chống lạm dụng gửi email spam làm cạn quota Gmail, Supabase hỗ trợ Cloudflare Turnstile hoặc hCaptcha:
   - Vào **Authentication** $\to$ **Bot Protection**.
   - Bật dịch vụ CAPTCHA mong muốn (Turnstile / hCaptcha).
   - Nhập `Site Key` và `Secret Key`.
2. Frontend và Flutter đã sẵn sàng nhận tham số `captchaToken` và tự động chuyển giao vào SDK Supabase.

---

## 3. Cơ chế Feature Flag & Quy trình Rollback

Để đảm bảo an toàn tuyệt đối và không gây gián đoạn cho người dùng khi Custom SMTP chưa được kích hoạt:

### Feature Flag:
- **Web**: Biến môi trường `VITE_AUTH_OTP_ENABLED` trong `frontend/.env.local`.
  - Giá trị: `true` (kích hoạt đầy đủ) hoặc `false` (mặc định tắt cho tới khi hoàn tất SMTP).
- **Mobile Flutter**: Biến môi trường biên dịch `AUTH_OTP_ENABLED`.
  - Truyền khi build: `--dart-define=AUTH_OTP_ENABLED=true` hoặc thêm `"AUTH_OTP_ENABLED": true` vào `env.json`.

### Tính tương thích ngược:
- **Luồng Link Recovery cũ vẫn hoạt động 100%**: Nếu người dùng mở email cũ chứa magic link (`type=recovery` hoặc `#access_token=...`), hệ thống tự động nhận diện và mở giao diện đặt lại mật khẩu mà không yêu cầu nhập mã OTP.

### Quy trình Rollback nhanh:
Nếu gặp sự cố gửi thư qua Gmail (ví dụ: hết hạn App Password, lỗi quota Gmail):
1. Đặt lại biến `VITE_AUTH_OTP_ENABLED=false` trong môi trường build.
2. Trên Supabase: Vào **Authentication** $\to$ **Email Templates** $\to$ Hoàn nguyên template về link `{{ .ConfirmationURL }}`.
3. Ứng dụng lập tức chuyển về luồng reset qua liên kết an toàn mà không cần sửa code.

---

## 4. Checklist Kiểm thử Dành cho Codex

Sau khi chủ dự án cấu hình xong Custom SMTP trên Supabase Dashboard, Codex thực hiện kiểm thử theo các bước sau:

- [ ] **1. Kiểm thử Request & Rate Limit:**
  - Mở `https://tap-hoa-bin.pages.dev/login?mode=forgot` hoặc ứng dụng Flutter.
  - Nhập email test và bấm "Gửi mã xác nhận OTP".
  - Kiểm tra giao diện đếm ngược 60s và hiển thị thông báo an toàn.
  - Thử bấm gửi lại nhiều lần để xác nhận lỗi 429 hiển thị tiếng Việt rõ ràng, không nuốt lỗi.
- [ ] **2. Kiểm thử Nhận Thư & Template:**
  - Mở hộp thư Gmail kiểm tra email được gửi từ `duongnguyendinhthang@gmail.com`.
  - Xác nhận tiêu đề và nội dung chứa mã `{{ .Token }}` gồm 8 chữ số, không chứa token hash hay mật khẩu trên URL.
- [ ] **3. Kiểm thử Xác thực OTP:**
  - Nhập mã sai $\to$ Kiểm tra thông báo lỗi tiếng Việt.
  - Nhập mã đúng với số 0 ở đầu (nếu có, ví dụ: `0xxxxxxx`) $\to$ Đảm bảo chuyển tiếp thành công sang form "Đặt mật khẩu mới".
- [ ] **4. Kiểm thử Chính sách Mật khẩu:**
  - Nhập mật khẩu < 8 ký tự hoặc chỉ có chữ $\to$ Kiểm tra lỗi validation.
  - Nhập 2 mật khẩu không khớp $\to$ Kiểm tra thông báo lỗi.
- [ ] **5. Kiểm thử Đổi Mật khẩu & Thu hồi Phiên:**
  - Nhập mật khẩu hợp lệ (8–72 ký tự, chữ và số) $\to$ Bấm "Lưu mật khẩu mới".
  - Xác nhận nhận thông báo thành công và yêu cầu đăng nhập lại.
  - Đăng nhập thử bằng mật khẩu cũ (phải thất bại) và mật khẩu mới (phải thành công).
- [ ] **6. Kiểm thử Kháng phiên Thường:**
  - Đang đăng nhập tài khoản thường, truy cập trực tiếp `/reset-password` mà không có tín hiệu recovery $\to$ Đảm bảo ứng dụng KHÔNG cho phép đổi mật khẩu ngay mà hiển thị form xác thực OTP.
