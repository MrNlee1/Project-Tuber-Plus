# Triển khai

1. Trỏ hai tên miền về máy chủ, ví dụ `api.` và `app.`.
2. Build web với địa chỉ thật: `.\deploy\build-web.ps1 -Api https://api.example.com -Web https://app.example.com`. Kết quả nằm ở `app/build/web-release`, Docker Compose dùng thẳng thư mục này.
3. Sao chép `deploy/.env.example` thành `deploy/.env`, điền giá trị và tạo khóa bằng `openssl rand -hex 32`.
4. Chạy `docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build`. Caddy tự xin chứng chỉ HTTPS. Migration tự chạy khi API khởi động.

**Tìm kiếm YouTube**: tạo khóa YouTube Data API v3 trong Google Cloud Console, giới hạn khóa cho riêng API này, rồi điền `YOUTUBE_API_KEY` vào `deploy/.env`. Mỗi lượt tìm tốn hạn mức; kết quả được giữ 6 giờ để đỡ tốn. Kiểm tra hạn mức hiện tại trong Console trước khi mở cho nhiều người.

**S3 và CDN**: đặt `STORAGE_DRIVER=s3` cùng các biến `S3_*`. File tải lên tạm vẫn nằm ở `/data/tmp`, nên API và worker phải dùng chung volume này. CDN đặt trước `/media/*`; đường dẫn đã chứa token nên cache theo URL là an toàn.

**Ký Android**: tạo keystore riêng rồi khai báo trong `app/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Không có file này thì bản release ký bằng khóa debug, không dùng để phát hành.

**Windows**: máy người dùng cần Microsoft Visual C++ Redistributable x64. File `.exe` chưa ký số nên SmartScreen có thể cảnh báo.

> Docker Compose, S3 và CI đã viết nhưng chưa chạy thử lần nào. Hãy thử trên máy chủ staging trước.

**Giám sát**: `/health` kiểm tra database và Redis, trả 503 khi lỗi. Lỗi ghi ra stderr. Chưa có bảng số liệu hay cảnh báo.

**Sao lưu**: `pg_dump` hằng ngày và sao lưu volume `media` (hoặc bật versioning của S3).

## Chia sẻ từ máy cá nhân để người thân thử

1. Build một lần sau mỗi lần sửa mã: `.\deploy\build-chia-se.ps1`.
2. Kiểm tại máy: `node deploy/chia-se.mjs --thu`, mở link in ra.
3. Mở ra internet: cần `cloudflared.exe` của Cloudflare, đặt đường dẫn vào biến `CLOUDFLARED`, rồi chạy `node deploy/chia-se.mjs`. Gửi nguyên link in ra, gồm cả mã.
4. Tắt chương trình là link ngừng. Xóa `backend/.data/ma-chia-se.txt` để đổi mã.

Người có link dùng chung dữ liệu với máy này: thấy video công khai, đăng ký tài khoản, tải video lên. Đừng đăng link nơi công cộng.

## Netlify

`netlify.toml` cho Netlify tự cài Flutter và dựng web mỗi khi đẩy mã lên `main`. Netlify chỉ chứa phần web: API, PostgreSQL, Redis và FFmpeg phải chạy ở nơi khác. Chưa nối máy chủ thì trang mở được, phát được video YouTube theo link, nhưng trang chủ, tìm kiếm, tài khoản và kho video báo lỗi máy chủ.
