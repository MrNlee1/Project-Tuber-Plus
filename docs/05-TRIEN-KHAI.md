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

1. Build sau mỗi lần sửa mã: `.\deploy\build-chia-se.ps1`. Kiểm tại máy: `node deploy/chia-se.mjs --thu`.
2. Cài Tailscale, đăng nhập (gói cá nhân miễn phí).
3. Chạy `node deploy/chia-se.mjs`. Lần đầu nó in một trang của Tailscale để bạn cho phép Funnel. Xong nó in link có mã và địa chỉ máy chủ.
4. File cài Android cho người thân: `.\deploy\build-android-chia-se.ps1 https://<địa chỉ máy chủ>`. File mang sẵn mã, nằm ở `backend/.data/TuBer-Plus.apk`, tải tại `<địa chỉ>/TuBer-Plus.apk`. Đổi mã thì phải dựng lại.
5. Tắt chương trình là link ngừng. Xóa `backend/.data/ma-chia-se.txt` để đổi mã.

Người có link dùng chung dữ liệu với máy này: thấy video công khai, đăng ký tài khoản, tải video lên. Đừng đăng link nơi công cộng. Đường hầm tạm của Cloudflare (`--cloudflare`) đã thử ngày 30/12/2026: tên miền được cấp nhưng không có trong DNS, nên không dùng được.

## Netlify

`netlify.toml` cho Netlify tự cài Flutter và dựng web mỗi khi đẩy mã lên `main`. Netlify chỉ chứa phần web; API, PostgreSQL, Redis và FFmpeg chạy ở máy nhà hoặc máy chủ khác.

1. Mở máy chủ theo mục trên, chép địa chỉ `https://....ts.net`.
2. Trên Netlify: Project configuration, Environment variables, thêm `MAY_CHU` bằng địa chỉ đó, không có dấu `/` ở cuối. Rồi Deploys, Trigger deploy.
3. Gửi người thân link `<địa chỉ Netlify>/?ma=<mã>`. Chỉ cần mở link có mã một lần trên mỗi máy.

Không có mã thì trang vẫn mở nhưng không có dữ liệu. Web gọi thẳng về máy chủ, không đi vòng qua Netlify, nên tải video lên không vướng giới hạn của Netlify.
