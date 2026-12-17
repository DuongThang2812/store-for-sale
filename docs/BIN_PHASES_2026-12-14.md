# BIN • Báo cáo ngày 14/12/2026

## Phạm vi

Mã nguồn trong nhánh feat/otp-password-recovery. Chưa push, chưa chạy migration lên Cloud, chưa cấu hình SMTP, chưa phát hành. Kiểm thử PostgreSQL dùng tài khoản và claim giả lập. Không dùng dữ liệu bán hàng thật.

| Giai đoạn | Đã triển khai | Còn cần làm |
| --- | --- | --- |
| 1 Bảo mật | Chuyển JWT người dùng vào store-api, kiểm tra profile, CORS, giới hạn dung lượng, quota tạo cửa hàng, OTP local 8 số trong 10 phút, cập nhật dependency. Thu hồi các phiên khác trên web. MFA tự nguyện cho chủ tiệm khi ghi sổ quỹ và công nợ nhà cung cấp. | Xác minh Auth thật và OTP Cloud. Màn hình liệt kê thiết bị, cảnh báo đăng nhập bất thường, xác thực lại các thao tác khác và giới hạn theo IP trên Cloud. |
| 2 API | Dùng chung POST store-api/operations/{tên RPC} cho bán, nhập, trả nợ, điều chỉnh, kiểm kê. Chỉ nhận RPC trong danh sách. | Chuyển các luồng đọc và thao tác còn lại. Web và Flutter vẫn dùng Supabase trực tiếp theo mặc định. Chưa chặn toàn bộ Data API. |
| 3 Dữ liệu | transaction_status trả về giao dịch do chính người gọi tạo, kiểm tra lại quyền. Thử sao lưu và khôi phục PostgreSQL cô lập. | Đối soát trên UI, lịch backup Cloud, mã hóa, giữ nhiều bản và thử khôi phục định kỳ. |
| 4 Nghiệp vụ | Cài đặt cửa hàng có sổ quỹ và báo cáo ngày. Công nợ nhà cung cấp qua supplier_entry, supplier_balances. Cảnh báo stock_alerts, expiry_alerts. Lô mới được phân bổ ưu tiên gần hết hạn, hoàn lô khi hủy đơn. | UI nhà cung cấp và hạn dùng. Trả một phần, phương thức hoàn tiền, phân bổ lô cũ và chi phí đầy đủ. |
| 5 Mobile | UUID v4 cho 5 luồng, lưu mã chờ theo tài khoản, cửa hàng và nội dung. Phân trang 200 dòng sản phẩm và khách nợ. Sửa hệ số quy đổi. Gán mã vạch theo đơn vị ở DB. | Quét camera, hàng đợi offline có xác nhận, thông báo đẩy, MFA trong Flutter, thử thiết bị thật. |
| 6 Vận hành | Workflow GitHub Actions, thời gian và trạng thái phản hồi trong log Edge, kiểm thử đồng thời, kiểm thử phục hồi. | Chạy CI trên GitHub, triển khai staging, kiểm thử tải, dashboard và cảnh báo, CD có phê duyệt. |

## Quy tắc cần lưu ý

- Một ca mở cho mỗi cửa hàng. Chủ tiệm ghi tiền đầu ca, chi phí, thu khác và thực đếm. Không nhập lại doanh thu và thu nợ. Nếu có hoàn tiền, chênh lệch để trống vì chưa có phương thức hoàn. Danh sách giao dịch theo thời gian có thể thay đổi khi giao dịch đang chạy hoàn tất. Đối soát sau khi các máy đã đồng bộ xong.
- Lợi nhuận ngày theo giờ Việt Nam, tính đơn còn hiệu lực trừ giá vốn, trừ chi đã ghi và cộng thu khác. Thiếu giá vốn thì trả null. Không tự trừ thanh toán nhà cung cấp lần nữa. Sổ quỹ chưa tự động ghi tiền mặt trả nhà cung cấp.
- Chỉ ghi nợ nhà cung cấp khi xác nhận số còn thiếu của từng phiếu nhập có nhà cung cấp. Không mặc định phiếu cũ là nợ. Chỉ chủ tiệm được ghi và xem sổ này.
- Cảnh báo hạn dùng trong vòng 30 ngày gồm cả quá hạn. Cần khai báo ngày qua set_batch_expiry. Lô mới chỉ liên kết phiếu nhập, không suy diễn hạn dùng của hàng cũ. Chưa tự chặn bán hàng hết hạn.
- Nếu giao dịch chưa có phản hồi thì giữ nguyên nội dung khi thử lại. Không thấy bản ghi chưa chứng minh giao dịch thất bại. Đổi giỏ, đổi phiên bản sản phẩm hoặc xóa dữ liệu ứng dụng có thể tạo mã khác. Không tự gửi giao dịch khi có mạng trở lại.
- Tự chọn giới hạn 10 cửa hàng mỗi tài khoản trong một giờ. Dùng STORE_ALLOWED_ORIGINS để thay danh sách origin của Edge. Flutter chỉ dùng mock khi bật BIN_DEMO=true.
- Không dùng bản sao lưu mẫu để phục hồi dữ liệu thật.

## Kiểm tra và phát hành

1. Từ thư mục gốc chạy npm --prefix backend test, npm --prefix frontend test, npm --prefix frontend run build và npm run db:test:isolated. Cần PostgreSQL với PG_BIN trỏ vào thư mục bin. Trong mobile chạy flutter analyze và flutter test.
2. Trên môi trường thử riêng, xác nhận có backup, đối chiếu lịch sử migration, áp dụng lần lượt 202612140001 đến 202612140004. Không reset Cloud. Kiểm tra quyền auth.mfa_factors và chính sách RLS bằng tài khoản chủ, nhân viên và cửa hàng thứ hai.
3. Triển khai store-api trước các client. Kiểm tra JWT, CORS, mã lỗi khi thiếu quyền, giới hạn dung lượng, tạo cửa hàng và hồi phục sau mất mạng. Không tắt xác thực JWT để xử lý lỗi cấu hình.
4. Chỉ bật VITE_BIN_EDGE_OPERATIONS=true và BIN_EDGE_OPERATIONS=true khi 5 luồng đã qua kiểm thử. Tắt cờ và build lại nếu cần quay về RPC trực tiếp. Không tự gửi lại qua kênh thứ hai khi chưa biết trạng thái giao dịch.
5. Thử đăng ký MFA, đăng nhập phiên mới, ghi sổ trước và sau khi xác thực, hủy đơn, chốt ca, so sánh báo cáo và tồn kho. Chỉ phát hành sau khi kiểm tra trên staging và xác nhận phương án khôi phục.
