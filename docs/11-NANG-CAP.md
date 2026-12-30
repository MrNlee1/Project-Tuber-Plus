# Nâng cấp nền tảng video và âm nhạc (30/12/2026)

Nâng cấp trên dự án có sẵn, không viết lại. Sao lưu trước khi sửa: `D:\TuBerPlus-backup\2026-12-30\` (mã nguồn, cơ sở dữ liệu, file media).

## Thay đổi kiến trúc bắt buộc

| Mục | Nội dung |
|---|---|
| Nguyên nhân | Trang xem YouTube, video ngắn và KTV mỗi nơi tự tạo trình phát, nên đổi trang là mất phiên hoặc có thể phát chồng. Dời khung YouTube trong trang làm nó tải lại |
| Thay đổi | Một bộ phát (`player/player.dart`) giữ một phiên. Khung hình nằm cố định ở `ui/stage.dart`, các trang chỉ báo vị trí cần hiện |
| Phần bị ảnh hưởng | `app/lib/player/`, các trang xem, video ngắn, KTV, mini player |
| Rủi ro | Hồi quy phát video. Kiểm bằng các bộ test cũ và mới |
| Dữ liệu | Migration `002_library_sync.sql` chỉ thêm bảng, cột và đổi khóa chính của `playlist_items`; không xóa dòng nào |
| Quay lại | Giải nén `source.tgz`, dừng API, chép lại thư mục `data` từ bản sao lưu. Dữ liệu tạo sau lúc sao lưu sẽ mất |

## Báo cáo từng giai đoạn

| Giai đoạn | Đã làm | File chính | Kiểm bằng | Còn lại và rủi ro |
|---|---|---|---|---|
| 1 Rà soát | Đọc mã, sao lưu, lập kế hoạch | — | Bộ test cũ | — |
| 2 Bộ phát chung | Một phiên, mở/đóng tuần tự, bỏ tín hiệu của phiên cũ | `player/` | `player_test`, `web-platform` (PE), `web-leak` | Android, iOS, macOS chưa chạy |
| 3 Mini Player, toàn màn hình | Dùng lại đúng khung đang phát | `ui/stage.dart`, `ui/player_box.dart` | `web-platform` (MP, FS) | Chưa thử xoay máy và nút Back trên điện thoại |
| 4 Hàng đợi, tự phát | Phát tiếp theo, lặp, trộn, lưu vị trí | `queue.dart`, `up_next.dart` | `queue_test`, `web-platform` (Q), `web-next` | — |
| 5 File trên máy | Chọn nhiều file, thư viện, file hỏng | `local_media.dart`, `ui/local.dart` | `web-platform` (LM), `web-faults` | Web phải chọn lại file sau khi tải lại trang |
| 6 Lịch sử, yêu thích, playlist | Trộn video trong kho và YouTube | `library.ts`, `ui/pages.dart` | `backend-unit-e2e` | — |
| 7 Video ngắn | Tách truy vấn, đối chiếu danh sách Shorts của kênh | `youtube.ts`, `ui/shorts.dart` | `web-search-shorts`, `web-shorts` | Video chưa xác nhận được thì không hiện |
| 8 Đồng bộ, đăng nhập | Hàng chờ ngoại tuyến, gộp thay đổi, làm mới token an toàn | `sync.dart`, `sync.ts`, `auth.ts` | `sync_test`, `sync.test.ts`, `web-platform` (SY, AU) | — |
| 9 Giao diện | Thiết bị, bộ nhớ, hẹn giờ tắt, giao diện sáng/tối | `ui/account.dart`, `ui/now.dart` | `ui_test`, ảnh | Cần người dùng đánh giá |
| 10 QA | Chạy lại toàn bộ, mô phỏng sự cố | `tests-web/` | [07-QA.md](07-QA.md) | Xem lỗi tồn tại |

## Lỗi tìm thấy khi kiểm thử lần cuối và đã sửa

| Lỗi | Nguyên nhân |
|---|---|
| Video ngắn YouTube thỉnh thoảng lặp lại thay vì chuyển bài | Trình phát YouTube có lúc tự quay về đầu mà không báo hết; gói `youtube_player_iframe` có lúc trả độ dài 0 |
| Phụ đề YouTube tự bật | YouTube tự bật khi tiếng của video trùng tiếng giao diện, bỏ qua tham số tắt |
| Mở video ngắn từ kết quả tìm lại bị chen video ngoài kết quả | Phần gợi ý liên quan chạy cả trong danh sách tìm |
| Video cũ phát tiếp phía sau khi mở trang Video ngắn | Trang không đóng phiên của nơi khác |
| Bấm "Thử lại" sau khi mất mạng thì phát từ đầu | Không truyền lại vị trí |
| Bộ nhớ trình duyệt đầy thì thay đổi không tới máy chủ | Lỗi ghi bộ nhớ làm dừng luôn việc gửi |
| File gốc đã xóa nhưng báo sai là không hỗ trợ định dạng | Thông báo không tính trường hợp này |

## Bổ sung cuối ngày 30/12/2026

| Việc | Đã làm | Kiểm bằng |
|---|---|---|
| Đổi mục không ngắt video | Vào Hát Karaoke khi đang xem: video chuyển sang khung nhỏ và phát tiếp. Vào Video ngắn: video cũ dừng, video ngắn phát ngay | `web-tabs`, `ktv_test` |
| Sang tab trình duyệt khác | Video trong kho phát tiếp trên máy tính; nút Cửa sổ nổi cho cả YouTube (`web/float.js`, trình phát chính thức) | `web-tabs` |
| Giao diện phát | Hai cột: khung hình lớn, danh sách kết hợp hoặc hàng đợi, video liên quan lọc theo kênh; điện thoại ghim khung hình ở trên (`ui/play_panel.dart`) | `web-tabs`, `web/30`, `web/32` |
| Thẻ nhạc | Đọc tên bài, ca sĩ, album, ảnh bìa ngay trên máy (`tags.dart`) | `tags_test`, `web-tags` |
| Đăng xuất từ xa | Có hiệu lực ngay | `auth.test.ts`, `web-tags` |
| Lỗi tua YouTube trên web | Gói `youtube_player_iframe` gửi lệnh tua hai tham số nhưng trang nhúng chỉ hiểu một, nên mọi lệnh tua từ ứng dụng bị bỏ qua; nay gọi thẳng | `web-tabs` |

## Thanh nút, cửa sổ nổi, bản chia sẻ

| Việc | Đã làm | Kiểm bằng |
|---|---|---|
| Cửa sổ nổi tự phát khi mở và khi đóng | Mở: phát ngay, bị chặn tiếng thì phát tắt tiếng kèm thanh bật tiếng. Đóng: trang phát tiếp đúng chỗ (`web/float.js`, `float_player.js`, `create_web.dart`) | `web-controls`, `web/40` |
| Thanh nút chung | Phát, trước, sau, tiếng, thời gian; phụ đề, cài đặt, cửa sổ nổi, thu nhỏ, chế độ rạp, toàn màn hình (`ui/controls.dart`). Với YouTube thanh nằm dưới khung, không phủ lên trình phát | `web-controls`, `web/41` đến `web/44` |
| Danh sách kết hợp không có video ngắn | Máy chủ và ứng dụng cùng lọc; video dưới 3 phút được hỏi lại với YouTube | `core.test.ts`, `up_next_test`, `web-controls` |
| Bản chia sẻ một link | Web và API chung địa chỉ, có mã vào cửa (`deploy/chia-se.mjs`) | `web-phone`, `web/50` đến `web/57` |
| Dùng trên điện thoại | Karaoke ở thanh dưới, tìm bằng giọng nói, vuốt xuống để thu nhỏ, tiếng phát tiếp khi ẩn trang, cài như ứng dụng, file APK | `mobile_test`, `web-phone`, `web/58` đến `web/61` |
| Nhạc tự do, nghe khi khóa máy | Tìm album Creative Commons, phát cả album, lưu bài trên máy, hiện giấy phép | `library.test.ts`, `free_music_test`, `web-phone`, `web/63` đến `web/65` |
