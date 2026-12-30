# TuBer Plus: thiết kế UI/UX

## 1. Nguyên tắc

1. Bố cục quen tay với người từng dùng trang xem video: header, sidebar, lưới thumbnail 16:9, trang xem hai cột.
2. Nhận diện riêng: logo, bảng màu và biểu tượng tự vẽ. Không dùng logo, màu đỏ đặc trưng hay tài sản đồ họa của YouTube.
3. Không có vị trí quảng cáo trong bất kỳ layout nào.
4. Không hiển thị số liệu không có thật. Video chưa có lượt xem ghi "Chưa có lượt xem".

## 2. Nhận diện

- **Logo**: hình tam giác phát bo góc lồng trong chữ "+", vẽ bằng `CustomPainter`.
- **Màu nhấn**: ngọc lam `#19C6B0`; màu phụ hổ phách `#FFB648`.

| Token | Dark (mặc định) | Light |
|---|---|---|
| `background` | `#0E1012` | `#FAFBFB` |
| `surface` | `#171A1D` | `#FFFFFF` |
| `surfaceHigh` | `#23282C` | `#E9EDEE` |
| `text` | `#F3F5F6` | `#12181B` |
| `textMuted` | `#A5AEB4` | `#566168` |
| `accent` | `#19C6B0` | `#00796B` |

Khoảng cách theo bội số 4. Bo góc: thumbnail 12, chip 8, nút 20. Chuyển động 150–250 ms, tôn trọng thiết lập giảm chuyển động của hệ điều hành.

## 3. Điểm ngắt

| Bề rộng | Điều hướng | Lưới |
|---|---|---|
| < 700 | Bottom Navigation 4 mục | 1 cột |
| 700–1099 | Sidebar thu gọn (72 px) | 2–3 cột |
| ≥ 1100 | Sidebar mở (232 px), thu gọn được | 3–6 cột, mỗi ô tối thiểu 280 px |

## 4. Desktop

```
┌ ☰ Logo ───────[ Tìm kiếm            ][🔍]──────── [Tải lên] 🔔 (A) ┐
├──────────┬──────────────────────────────────────────────────────────┤
│ Trang chủ│ [Tất cả][Âm nhạc][Công nghệ][Giáo dục]...                 │
│ Video ngắn│ ┌16:9──┐ ┌──────┐ ┌──────┐ ┌──────┐                      │
│ Khám phá │ │  3:21│ │      │ │      │ │      │                       │
│ Theo dõi │ └──────┘ └──────┘ └──────┘ └──────┘                       │
│ Lịch sử  │ (A) Tiêu đề tối đa 2 dòng                                 │
│ Playlist │     Kênh · lượt xem · thời gian đăng                      │
│ Yêu thích├──────────────────────────────────────────────────────────┤
│ Đã tải lên│ Mini Player (khi rời trang xem)                          │
│ Thư viện │                                                           │
│ Cài đặt  │                                                           │
└──────────┴──────────────────────────────────────────────────────────┘
```

## 5. Mobile

```
┌ Logo        🔍 🔔 (A)┐
│ [chip][chip][chip]   │
│ ┌────── 16:9 ──────┐ │
│ └──────────────────┘ │
│ (A) Tiêu đề          │
│     Kênh · 12 lượt   │
├─ Mini Player ────────┤
│ Trang chủ | Video ngắn | Đăng ký | Thư viện │
└──────────────────────┘
```

Cuộn vô hạn có kiểm soát: mỗi lần tải 24 video, tự tải tối đa 3 trang liên tiếp, sau đó hiện nút "Xem thêm".

## 6. Trang xem

Desktop: cột trái là trình phát, tiêu đề, kênh, nút theo dõi, yêu thích, lưu playlist, chia sẻ, mô tả và bình luận. Cột phải 380 px là video liên quan. Dưới 1000 px dồn về một cột.

Trình phát: phát/dừng, tua, âm lượng, phụ đề, chất lượng, tốc độ, PiP (nơi nền tảng hỗ trợ), toàn màn hình.

Nguồn YouTube: dùng trình phát nhúng chính thức, không phủ gì lên trên, không có Mini Player hay phát nền. Luôn có nút "Mở trên YouTube" và dòng ghi chú "Trình phát này do YouTube kiểm soát và có thể hiện quảng cáo của YouTube".

## 7. Mini Player

Thanh 64 px ở cạnh dưới: khung hình, tiêu đề, Play/Pause, đóng. Bấm vào thân thanh để mở lại trang xem mà không tải lại luồng phát.

## 8. Video ngắn

`PageView` dọc, khung 9:16 căn giữa trên desktop. Cột nút bên phải: yêu thích, bình luận, chia sẻ, âm lượng. Phím mũi tên hoặc vuốt để chuyển. Lượt xem chỉ tính khi đã xem thật (xem mục lượt xem trong tài liệu kiến trúc).

## 9. Trạng thái và khả năng tiếp cận

- Mỗi màn hình có đủ bốn trạng thái: đang tải, rỗng (kèm hành động gợi ý), lỗi (kèm nút Thử lại), có dữ liệu.
- Tương phản chữ tối thiểu 4,5:1. Vùng chạm tối thiểu 44 px. Mọi nút chỉ có biểu tượng đều có tooltip/nhãn.
- Phím tắt trên desktop/web: Space phát/dừng, ←/→ tua 5 giây, F toàn màn hình, M tắt tiếng.

## Phòng hát Karaoke (`/ktv`)

Desktop: sân khấu bên trái, tìm bài và hàng chờ bên phải. Điện thoại: xếp dọc. Dưới sân khấu là tên bài, bài tiếp theo, Hát lại, Bài tiếp theo, Mở rộng. Không đặt gì đè lên trình phát YouTube. Kết quả từ kho và từ YouTube nằm ở hai nhóm riêng, ghi rõ nhóm nào có thể có quảng cáo.
