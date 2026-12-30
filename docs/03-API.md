# API

Sinh từ `docs/openapi.json`. Bản tương tác: `http://localhost:8080/docs`.

| Phương thức | Đường dẫn | Cần đăng nhập |
|---|---|---|
| GET | `/health` | Không |
| POST | `/auth/register` | Không |
| POST | `/auth/login` | Không |
| POST | `/auth/refresh` | Không |
| POST | `/auth/logout` | Không |
| GET | `/me` | Có |
| PATCH | `/me` | Có |
| DELETE | `/me` | Có |
| POST | `/videos` | Có |
| GET | `/videos/{id}` | Không |
| PATCH | `/videos/{id}` | Có |
| DELETE | `/videos/{id}` | Có |
| PUT | `/videos/{id}/subtitles/{lang}` | Có |
| POST | `/videos/{id}/play` | Không |
| POST | `/videos/{id}/progress` | Không |
| POST | `/videos/{id}/report` | Không |
| GET | `/categories` | Không |
| GET | `/feed` | Không |
| GET | `/search` | Không |
| GET | `/videos/{id}/related` | Không |
| POST | `/me/recommendations/reset` | Có |
| GET | `/channels/{id}` | Có |
| GET | `/channels/{id}/videos` | Có |
| PUT | `/channels/{id}/subscription` | Có |
| DELETE | `/channels/{id}/subscription` | Có |
| GET | `/me/subscriptions` | Có |
| GET | `/me/subscriptions/feed` | Có |
| PUT | `/videos/{id}/like` | Có |
| DELETE | `/videos/{id}/like` | Có |
| GET | `/me/likes` | Có |
| GET | `/me/videos` | Có |
| GET | `/me/history` | Có |
| DELETE | `/me/history` | Có |
| GET | `/me/continue` | Có |
| DELETE | `/me/history/{id}` | Có |
| GET | `/videos/{id}/comments` | Có |
| POST | `/videos/{id}/comments` | Có |
| DELETE | `/comments/{id}` | Có |
| GET | `/me/playlists` | Có |
| POST | `/playlists` | Có |
| GET | `/playlists/{id}` | Có |
| PATCH | `/playlists/{id}` | Có |
| DELETE | `/playlists/{id}` | Có |
| PUT | `/playlists/{id}/items/{videoId}` | Có |
| DELETE | `/playlists/{id}/items/{videoId}` | Có |
| GET | `/me/notifications` | Có |
| POST | `/me/notifications/read` | Có |
| GET | `/youtube/status` | Không |
| GET | `/youtube/popular` | Không |
| GET | `/youtube/related` | Không |
| GET | `/youtube/search` | Không |
| POST | `/me/sync` | Có |
| GET | `/me/queue` | Có |
| GET | `/me/sessions` | Có |
| DELETE | `/me/sessions/{id}` | Có |
| GET | `/me/youtube/{id}` | Có |

`POST /me/sync` nhận một lô thay đổi, mỗi thay đổi có mã riêng nên gửi lại không chạy hai lần. Loại: `like`, `progress`, `history.*`, `playlist.*`, `setting`, `queue`.
