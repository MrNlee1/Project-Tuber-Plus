# Tính năng theo nền tảng và giới hạn

**Đã thử**: chạy thật, có bằng chứng. **Chưa thử**: có mã, chưa chạy trên nền tảng đó. **Không**: chưa làm.

| Tính năng | Web (Edge) | Windows | Android | iOS | macOS |
|---|---|---|---|---|---|
| Build | Đã thử | Đã thử | Build được, chưa cài lên máy | Chưa build | Chưa build |
| Phát video HLS | Đã thử | Đã thử | Chưa thử | Chưa thử | Chưa thử |
| Phát khi thu nhỏ/chạy nền | Chưa thử khi ẩn tab | Đã thử | Chưa thử | Chưa thử | Chưa thử |
| Picture-in-Picture | Đã thử | Đã thử | Chưa thử | Không | Không |
| Điều khiển qua hệ thống | Có siêu dữ liệu, chưa thử nút | Đã thử | Chưa thử | Chưa thử | Chưa thử |
| Màn hình khóa | Chưa thử | Chưa thử | Chưa thử | Chưa thử | Không áp dụng |
| Tai nghe Bluetooth thật | Chưa thử | Chưa thử | Chưa thử | Chưa thử | Chưa thử |
| Video YouTube | Đã thử với khóa thật | Mở YouTube bên ngoài | Trình phát nhúng, chưa thử | Trình phát nhúng, chưa thử | Trình phát nhúng, chưa thử |

## YouTube

- Ứng dụng không hiển thị quảng cáo của riêng mình. Video YouTube **vẫn có thể có quảng cáo** do YouTube chèn; ứng dụng không chặn hay gỡ.
- Không phát nền, không tải xuống, không lấy luồng từ YouTube.
- Tìm kiếm YouTube cần khóa YouTube Data API của bạn. Mặc định 100 lượt tìm mỗi ngày cho cả hệ thống.
- Khi hiện kết quả YouTube, trình duyệt tải ảnh từ `i.ytimg.com` và có thể tải phông cho emoji từ `fonts.gstatic.com`. Khi phát, trình phát kết nối tới máy chủ của YouTube/Google.

- Trang chủ hiện danh sách phổ biến ở Việt Nam (không tốn lượt tìm). Danh sách do YouTube chọn, không theo sở thích từng người. Đổi vùng bằng `YOUTUBE_REGION`.
- Trang tìm kiếm và phòng KTV: mỗi từ khóa mới, bộ lọc mới hoặc lần bấm "Xem thêm từ YouTube" tốn một lượt.
- Chỉ hiện video công khai, cho nhúng, không giới hạn tuổi, không chặn ở vùng đã chọn. Chưa kiểm tra bản quyền từng video.
- Video YouTube vào được lịch sử, yêu thích, playlist và hàng đợi. Máy chủ chỉ lưu mã video và siêu dữ liệu, làm mới hoặc xóa trong 30 ngày.
- Phụ đề YouTube tắt sẵn; bật bằng nút CC của YouTube.

- Video ngắn YouTube: API không có cờ "Shorts", nên khi tìm, máy chủ chỉ giữ video có trong danh sách Shorts của chính kênh đó, không đoán theo tỉ lệ hay độ dài. Video chưa xác nhận được thì không hiện. Cách đọc danh sách này không có trong tài liệu chính thức của YouTube nên có thể đổi. Tìm video ngắn tốn một lượt tìm.
- Trên trình phát YouTube, thao tác vuốt thuộc về YouTube. Muốn chuyển video thì vuốt ở dải tên bên dưới, bấm nút mũi tên, hoặc để hết video.
- Video tự phát tiếp luôn liên quan đến video vừa xem: cùng kênh, trùng thẻ hoặc trùng chủ đề trong tiêu đề; trong kho còn tính cùng danh mục. Không có video liên quan thì dừng. YouTube đã bỏ danh sách "video liên quan" khỏi API, nên máy chủ tự chọn từ 50 video mới nhất của cùng kênh và bảng phổ biến cùng danh mục (4 đơn vị hạn mức, không tốn lượt tìm). Kết quả có thể khác gợi ý trên youtube.com.
- Video YouTube dài hơn 60 giây tự chuyển khi hết: người dùng thử tay trên trình duyệt thường ngày 30/12/2026 và báo chạy tốt. Bộ test tự động chưa kiểm được, vì YouTube ngắt luồng quanh giây 60 trong trình duyệt tự động.
- Tự chuyển tiếp chạy cho video ngắn, video dài và YouTube, tắt được bằng công tắc. Không chuyển khi đang gõ. Với YouTube, chỉ chuyển khi ứng dụng đang hiện; không phát nền. Trong ứng dụng, video YouTube thu nhỏ vẫn nhìn thấy được.

## Hát Karaoke

- Bài trong kho của bạn hát không quảng cáo. Bài từ YouTube phát bằng trình phát chính thức và có thể có quảng cáo.
- Kho hiện chỉ có video mẫu, chưa có bài karaoke nào. Cần tải lên bài bạn có quyền dùng.
- Chưa có: chấm điểm, micro và tiếng vang, đổi tông, dùng điện thoại làm điều khiển.
- Rời trang KTV thì bài đang hát thu nhỏ và phát tiếp; đóng khung thu nhỏ là dừng.
- Mới thử trên Web.

## File trên máy

- File chỉ nằm trên máy, không tự tải lên máy chủ và không vào đồng bộ.
- Trên web phải chọn lại file sau khi tải lại trang, vì trình duyệt không cho giữ quyền đọc.
- Đã phát được trên Edge: MP4, MOV, MKV, WebM, MP3, AAC, M4A, WAV, FLAC (mỗi loại một file mẫu). Trình duyệt và thiết bị khác chưa thử.
- Tên bài, ca sĩ, album đọc được từ MP3, FLAC, M4A, WAV, OGG, Opus. Ảnh bìa mới có trên web; bản Windows và Android chưa hiện. Ảnh bìa trong file OGG/Opus chưa được thử.

## Chưa làm

- Truyền lên TV.
- Tải nội dung về xem ngoại tuyến trên web.
- YouTube thu nhỏ trên Android: rời trang thì đóng.
- Phụ đề tự chọn từ máy chỉ dùng cho lần xem đó.

## Kỹ thuật

- Đăng xuất một thiết bị từ xa có hiệu lực ngay ở yêu cầu kế tiếp của thiết bị đó.
- Cửa sổ nổi cho YouTube cần trình duyệt có Document Picture-in-Picture (Chrome, Edge trên máy tính) và phải bấm nút để mở; trình duyệt không cho trang web tự mở khi đổi tab. Điện thoại không có.
- Cửa sổ nổi YouTube tự phát hình ngay khi mở, nhưng trình duyệt thường chỉ cho tự phát khi tắt tiếng. Lúc đó có thanh "Bấm vào đây để bật tiếng" dưới khung hình; bấm một lần. Đóng cửa sổ thì trang tự phát tiếp, có tiếng.
- Chất lượng video YouTube chỉ đổi được trong bánh răng của khung YouTube. Tua, tốc độ, phụ đề, âm lượng dùng được ở thanh nút của ứng dụng.
- Danh sách kết hợp không có video ngắn. Mở một video ngắn ở trang xem mà kênh đó không có video dài liên quan thì hết video sẽ dừng.
- Link chia sẻ từ máy cá nhân (`deploy/chia-se.mjs`): máy phải bật; địa chỉ đổi mỗi lần chạy lại; mọi người dùng chung hạn mức tìm YouTube 100 lượt mỗi ngày. Mới thử trên trình duyệt giả lập điện thoại, chưa thử điện thoại thật.
- iPhone: nút Toàn màn hình của ứng dụng có thể không phóng được khung YouTube; dùng nút trong khung. Video có thể cần chạm một lần mới có tiếng.
- Cửa sổ nổi YouTube: lúc chuyển qua lại, video tải lại và tiếp từ đúng vị trí, nên YouTube có thể chèn quảng cáo của họ.
- Trên trình duyệt máy tính, sang tab khác thì video trong kho vẫn phát tiếp. Trên điện thoại và ứng dụng cài đặt, nội dung không có quyền phát nền vẫn dừng.
- Bộ nhớ trình duyệt đầy: thay đổi vẫn gửi lên máy chủ, nhưng phần chưa gửi mất khi đóng trang. Ứng dụng có báo.

- Tải lên MP4/WebM, phát bằng HLS. Chưa sinh DASH.
- App cài đặt không tự đổi chất lượng theo mạng.
- Liên kết media đã phát ra còn hiệu lực tối đa 24 giờ sau khi video chuyển sang riêng tư.
- Có gửi báo cáo vi phạm, chưa có màn hình cho quản trị viên xử lý.
- Chưa có quên mật khẩu, xác minh email, bảng số liệu và cảnh báo.
- Trang chủ, tìm kiếm và video liên quan chấm điểm trên toàn bộ video. Đã đo ở 10.000 video; nhiều hơn đáng kể thì cần thu hẹp tập ứng viên trước.
- `flutter analyze` đang bỏ qua cảnh báo API cũ (`deprecated_member_use`).
- Bước lint của gói `webview_flutter_android` bị tắt khi build release vì công cụ lint tự lỗi với JDK 17. Lint của app vẫn chạy.

## Pháp lý

- Chưa tra cứu nhãn hiệu "TuBer Plus". Tên này gần với "YouTube" nên có nguy cơ bị phản đối; nên hỏi luật sư trước khi phát hành.
- Người tải lên phải xác nhận quyền. Hệ thống không tự nhận diện nội dung vi phạm bản quyền.
- Cần tự soạn điều khoản sử dụng, chính sách quyền riêng tư và quy trình gỡ nội dung.
- Phát khi tắt màn hình trên điện thoại chỉ áp dụng cho nhạc, video trong kho có quyền phát nền và file trên máy. YouTube không cho phát nền nên video YouTube, kể cả karaoke, dừng khi tắt màn hình.
- Vuốt xuống để thu nhỏ: khung YouTube tự nhận mọi thao tác chạm bên trong nó, nên với YouTube phải vuốt ở dải trên cùng, thanh nút hoặc nội dung bên dưới.
- Tìm bằng giọng nói cần Chrome, Edge hoặc Safari; trình duyệt chuyển tiếng nói tới Google, Microsoft hoặc Apple. Trong app cài trên iPhone có thể không dùng được, khi đó dùng micro của bàn phím.
- iPhone chỉ cài được bản web từ Safari, không có file cài riêng. File APK ký bằng khóa thử nghiệm của máy này.
- Trên điện thoại, video trong kho phát tiếng từ file riêng `audio.m4a`, hình câm chạy theo, nên tắt màn hình chỉ dừng hình. File này chỉ được cấp cho nội dung có quyền phát nền. Media đặt ở S3 xử lý trước bản này chưa có file tiếng, phải tải lên lại.
- Mới kiểm bằng trình duyệt giả lập ẩn trang; chưa kiểm trên iPhone thật khi khóa máy.
- Nhạc tự do lấy từ Internet Archive, chỉ hai bộ Netlabels và Free Music Archive có giấy phép Creative Commons (`backend/src/free-music.ts`). Không cần khóa. Gần như không có nhạc Việt. Phần lớn giấy phép là phi thương mại (NC): nếu kinh doanh ứng dụng thì phải bỏ nguồn này hoặc lọc lại.
- Điện thoại phát thẳng file của archive.org nên họ thấy địa chỉ mạng của người nghe; lúc họ quá tải thì bài phát chậm hoặc lỗi. Bài đã lưu chỉ nằm trên thiết bị, không đồng bộ.
