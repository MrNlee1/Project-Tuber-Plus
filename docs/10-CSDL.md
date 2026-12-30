# Cơ sở dữ liệu

PostgreSQL 18. Định nghĩa đầy đủ: [`backend/migrations/`](../backend/migrations/001_init.sql). Migration tự chạy khi API khởi động.

| Bảng | Nội dung | Tham chiếu |
|---|---|---|
| `users` | Tài khoản và cài đặt cá nhân hóa | — |
| `channels` | Kênh, mỗi người một kênh | `users` |
| `refresh_tokens` | Phiên đăng nhập, lưu dạng băm | `users` |
| `categories` | Danh mục | — |
| `videos` | Video, quyền sở hữu, trạng thái, chỉ mục tìm kiếm | `categories`, `channels` |
| `subtitles` | Phụ đề theo ngôn ngữ | `videos` |
| `subscriptions` | Theo dõi kênh | `channels`, `users` |
| `likes` | Yêu thích | `users`, `videos` |
| `comments` | Bình luận | `users`, `videos` |
| `playlists` | Playlist | `users` |
| `playlist_items` | Video trong playlist | `playlists`, `videos` |
| `watch_history` | Lịch sử và vị trí xem dở | `users`, `videos` |
| `view_sessions` | Phiên xem dùng để tính lượt xem | `videos` |
| `interests` | Danh mục quan tâm | `categories`, `users` |
| `notifications` | Thông báo | `users`, `videos` |
| `reports` | Báo cáo vi phạm | `users`, `videos` |
| `ext_videos` | Mã và siêu dữ liệu video YouTube, tối đa 30 ngày | — |
| `yt_history`, `yt_likes` | Lịch sử và yêu thích của video YouTube | `users`, `ext_videos` |
| `lib_marks` | Mốc thay đổi cuối của từng mục, để bỏ qua thao tác cũ đến muộn | `users` |
| `sync_ops` | Thao tác đã xử lý, để gửi lại không chạy hai lần | `users` |
| `user_queues` | Hàng đợi của từng thiết bị | `users` |

Xóa tài khoản sẽ xóa theo kênh, video và dữ liệu cá nhân. Báo cáo vi phạm được giữ nhưng bỏ thông tin người báo cáo.
