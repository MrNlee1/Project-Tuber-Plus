# Cài đặt và chạy trên máy phát triển (Windows)

Cần: Node.js 22+, FFmpeg trong PATH, Redis, Flutter 3.50.4. PostgreSQL được tải kèm qua npm, không cần cài.
Trên máy này công cụ nằm ở `D:\dev-tools` và không được thêm vào PATH hệ thống.

## Backend

```powershell
cd "D:\YouTube no ads\backend"
npm ci
npm run build
$env:REDIS_SERVER="D:\dev-tools\redis\Redis-8.12.2-Windows-x64-msys2\redis-server.exe"
npm run dev
```

API ở `http://localhost:8080`, tài liệu ở `/docs`. Dữ liệu ở `backend/.data`. Nạp video mẫu: `node scripts/seed.mjs`.

## Bật tìm kiếm YouTube

1. Trong Google Cloud Console: tạo dự án, bật **YouTube Data API v3**, tạo **API key** và giới hạn khóa cho riêng API đó.
2. Lưu khóa (không hiện khi dán): `powershell -ExecutionPolicy Bypass -File "D:\YouTube no ads\deploy\dat-khoa-youtube.ps1"`
3. Kiểm tra: `node "D:\YouTube no ads\backend\scripts\check-youtube.mjs"`
4. Khởi động lại backend.

Khóa nằm trong `backend/.env`, không đưa vào git. Mặc định Google cho 100 lượt tìm mỗi ngày cho cả hệ thống (tài liệu Google, 12/2026); từ khóa trùng trong 6 giờ không tốn thêm.

## Ứng dụng

```powershell
$env:PATH="D:\dev-tools\flutter-sdk\flutter\bin;$env:PATH"
$env:PUB_CACHE="D:\dev-tools\pub-cache"
cd "D:\YouTube no ads\app"
flutter pub get
flutter build web --release --no-web-resources-cdn
node ..\deploy\serve-web.mjs
```

- **Windows**: `flutter build windows --release` (cần Developer Mode và Visual Studio Build Tools C++).
- **Android**: đặt `ANDROID_HOME=D:\dev-tools\android-sdk`, `JAVA_HOME` trỏ vào thư mục con của `D:\dev-tools\jdk17`, `GRADLE_USER_HOME=D:\dev-tools\gradle`, rồi `flutter build apk --release` hoặc `flutter build appbundle --release`.
- **iOS/macOS**: cần máy Mac có Xcode. Chạy `flutter build ipa --release` (cần tài khoản Apple Developer để ký) hoặc `flutter build macos --release`.

Mọi bản build nhận `--dart-define=API_BASE=https://api...` và `--dart-define=WEB_BASE=https://app...`.
Bản Android release chỉ chấp nhận HTTPS; bản debug cho phép HTTP để thử với máy cục bộ.

## Kiểm thử

```powershell
cd "D:\YouTube no ads\backend"; npm test
cd "D:\YouTube no ads\app"; flutter test
node "D:\YouTube no ads\deploy\audit-ads.mjs"
```

Khi backend và web đang chạy (cần Microsoft Edge; các script Windows mở cửa sổ app và bấm chuột thật, đừng dùng máy lúc đó):

```powershell
cd "D:\YouTube no ads\tests-web"; npm ci; node run.mjs; node platform.mjs; node faults.mjs; node next.mjs; node shorts.mjs; node search-shorts.mjs; node youtube.mjs; node ktv.mjs; node leak.mjs; node load.mjs
powershell -ExecutionPolicy Bypass -File "D:\YouTube no ads\deploy\windows-check.ps1"
powershell -ExecutionPolicy Bypass -File "D:\YouTube no ads\deploy\windows-pip-check.ps1"
```

Đo API (tự dựng database riêng, khoảng 1 phút): đặt `REDIS_SERVER` như trên rồi chạy `node scripts/perf.mjs` trong `backend`.

## Thử bản debug trên điện thoại Android

Bật gỡ lỗi USB, cắm máy, rồi chạy:

```powershell
D:\dev-tools\android-sdk\platform-tools\adb.exe reverse tcp:8080 tcp:8080
D:\dev-tools\android-sdk\platform-tools\adb.exe install "D:\YouTube no ads\dist-release\android-debug-localhost.apk"
```
