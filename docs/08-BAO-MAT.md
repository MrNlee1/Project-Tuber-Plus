# Báo cáo bảo mật

Đây là tự kiểm tra trong lúc phát triển, không thay cho kiểm thử xâm nhập độc lập.

| Hạng mục | Cách làm | Đã kiểm thử tự động |
|---|---|---|
| Mật khẩu | scrypt có muối; đăng nhập sai luôn báo cùng một câu | Có |
| Phiên | Access token 15 phút và phiên còn hiệu lực trong cơ sở dữ liệu (kiểm ở mỗi yêu cầu, nên thu hồi có hiệu lực ngay); refresh token xoay vòng, lưu dạng băm, dùng lại thì thu hồi cả chuỗi | Có |
| JWT giả | Từ chối `alg none` và chữ ký sai | Có |
| Phân quyền | Không sửa/xóa được video, playlist, bình luận của người khác | Có |
| Video riêng tư | Media cần token ký theo từng video | Có |
| File tải lên | Từ chối file giả và playlist độc hại; FFmpeg chỉ nhận định dạng cho phép | Có |
| Lượt xem | Server kiểm chứng thời gian xem | Có |
| Header và CORS | Helmet; danh sách nguồn cho phép | Có |
| Giới hạn tần suất | Lưu ở Redis; chặt hơn với đăng nhập, tải lên, bình luận | Chỉ quan sát thấy mã 429 |
| Xóa tài khoản | Cần mật khẩu; xóa luôn video | Có |
| Thư viện | `npm audit --omit=dev`: 0 lỗ hổng đã biết. Gói pub chưa quét lỗ hổng | Một phần |
| Quyền Android | Mạng, chạy nền phát media, giữ máy thức, thông báo. Không có quyền vị trí, danh bạ, mã quảng cáo | `evidence/android-quyen.txt` |

## Rủi ro còn lại

- Liên kết media còn dùng được tối đa 24 giờ sau khi video chuyển sang riêng tư.
- Chưa có xác minh email, đặt lại mật khẩu, xác thực hai bước.
- Bản Windows chưa ký số. Bản Android ký bằng khóa debug.
- Khi triển khai phải đặt `JWT_SECRET` và `MEDIA_SECRET` ngẫu nhiên, và cấu hình đúng `trust proxy`.
