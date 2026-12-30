# TuBer Plus: kiến trúc

## 1. Tổng quan

```
Flutter (Web · Windows · Android · iOS · macOS)
        │ REST + JWT
        ▼
NestJS API ──► PostgreSQL (dữ liệu gốc)
   │   └────► Redis (hàng đợi, giới hạn tần suất, cache YouTube)
   │                │
   │                ▼
   │          Worker FFmpeg ──► Storage (đĩa cục bộ hoặc S3) ──► CDN ──► trình phát
   └──► YouTube Data API v3 (chỉ khi có khóa API)
```

API và worker dùng chung mã nguồn. Có thể chạy một tiến trình (`WORKER_MODE=inline`) hoặc tách riêng (`api` / `worker`).

## 2. Quyết định chính

| Quyết định | Lý do | Đánh đổi |
|---|---|---|
| SQL trực tiếp qua `pg`, migration bằng file `.sql` | Truy vấn đề xuất và tìm kiếm cần SQL riêng; ít phụ thuộc | Tự viết ánh xạ kiểu |
| Tìm kiếm bằng `tsvector` + `unaccent` + `pg_trgm` | Gõ không dấu vẫn ra kết quả tiếng Việt, không cần thêm máy chủ tìm kiếm | Khi có hàng triệu video nên chuyển sang engine riêng |
| HLS fMP4 (H.264/AAC), nhiều mức chất lượng | Một bộ segment, chạy được trên mọi nền tảng đích | Chưa sinh DASH. Trên app cài đặt, "Tự động" chọn sẵn mức tối đa 720p, không tự đổi theo mạng; bản Web thì có |
| Access token 15 phút, refresh token xoay vòng, lưu dạng băm | Thu hồi được phiên; phát hiện token bị dùng lại | Cần gọi refresh định kỳ |
| Mật khẩu băm bằng scrypt có sẵn trong Node | Không cần module native | |

## 3. Quy tắc nội dung

- Người tải lên phải xác nhận quyền (`rights_basis`: tự sở hữu, được cấp phép, Creative Commons, phạm vi công cộng). Thiếu xác nhận thì API trả 400.
- Video chỉ công khai khi đã xử lý xong và có `rights_confirmed_at`.
- Có API báo cáo vi phạm bản quyền cho từng video.

## 4. Ranh giới với YouTube

Dữ liệu YouTube nằm ở module và mô hình riêng, không bao giờ có URL luồng phát. API chỉ trả `videoId`, siêu dữ liệu, thumbnail và liên kết gốc. Ứng dụng phát bằng trình phát nhúng chính thức, hoặc mở YouTube. Không có mã trích xuất luồng, tải xuống, chặn quảng cáo hay phát nền cho nguồn này. Cache siêu dữ liệu 6 giờ.

## 5. Lượt xem

Client gửi số giây đã xem thật theo từng phiên. Server chỉ cộng một lượt khi phiên đạt min(30 giây, 50% thời lượng), không cộng nhanh hơn thời gian thực đã trôi qua, và mỗi người chỉ được tính một lượt trên một video trong 6 giờ.

## 6. Đề xuất

Điểm = 0,30 × danh mục quan tâm + 0,25 × kênh theo dõi + 0,20 × chủ đề (tag) giống video đã xem lâu/yêu thích + 0,15 × độ mới + 0,10 × độ phổ biến (log lượt xem) − phạt video đã xem gần hết.

- Hồ sơ sở thích tính lúc truy vấn từ lịch sử, theo dõi và yêu thích; không lưu hồ sơ ẩn.
- Tắt cá nhân hóa: chỉ dùng độ mới và độ phổ biến.
- Đặt lại đề xuất: lưu mốc `reco_reset_at`, bỏ qua mọi tín hiệu cũ hơn mốc này.
- Xóa lịch sử: xóa thật các dòng lịch sử.

## 7. Dữ liệu thu thập

Email, tên hiển thị, mật khẩu băm, lịch sử xem, tương tác. Không thu thập vị trí, danh bạ, mã quảng cáo hay dấu vân tay thiết bị. Người chưa đăng nhập được nhận diện khi tính lượt xem bằng mã băm có khóa (HMAC) của địa chỉ IP. Database không lưu địa chỉ IP gốc.

## 8. Đồng bộ

Lịch sử, vị trí xem dở, playlist, yêu thích, theo dõi và sở thích nằm trên server. Client tải lại khi mở app, khi quay lại app và sau mỗi thay đổi. Vị trí xem dở dùng quy tắc "bản ghi mới nhất thắng".
