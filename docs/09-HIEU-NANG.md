# Báo cáo hiệu năng

Mọi số đo lấy trên một máy, server và client chạy chung, không qua Internet.

## API

```
CPU: Intel(R) Xeon(R) CPU E5-2680 v4 @ 2.40GHz · 10.000 video · 20 kết nối đồng thời · 5 giây mỗi mục
Trang chủ (khách)            154 req/s  p50 125 ms  p95 142 ms  p99 340 ms  lỗi 0
Trang chủ (cá nhân hóa)       60 req/s  p50 348 ms  p95 372 ms  p99 379 ms  lỗi 0
Tìm kiếm không dấu           116 req/s  p50 175 ms  p95 193 ms  p99 203 ms  lỗi 0
Tìm kiếm sai chính tả        136 req/s  p50 149 ms  p95 162 ms  p99 169 ms  lỗi 0
Chi tiết video              1391 req/s  p50 14 ms  p95 18 ms  p99 20 ms  lỗi 0
Video liên quan              108 req/s  p50 186 ms  p95 205 ms  p99 216 ms  lỗi 0
```

`backend/scripts/perf.mjs` báo lỗi nếu có yêu cầu hỏng hoặc p95 vượt 1 giây.

## Web

Web, máy chủ cục bộ, đệm trống: giao diện chạy và có dữ liệu sau 1200 ms; 9.66 MB qua mạng; 21 yêu cầu.

Lần tải đầu nặng vì gồm bộ dựng hình của Flutter. Trên mạng 10 Mbps, riêng phần tải mất khoảng 8 giây (ước tính từ dung lượng, chưa đo). Nén Brotli ở CDN và bộ nhớ đệm trình duyệt sẽ giảm con số này.

## Windows

Phát 720p: RAM 218 MB, CPU 0,7–1,4% của 28 luồng.

## Chưa đo

Độ mượt khi cuộn, pin và nhiệt trên điện thoại, mạng yếu, tải nhiều người dùng, tốc độ chuyển mã video dài.
