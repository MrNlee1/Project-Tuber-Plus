-- File chỉ có tiếng (audio.m4a) để điện thoại phát tiếp khi tắt màn hình. NULL: chưa tạo; false: video không có tiếng.
ALTER TABLE videos ADD COLUMN audio_file boolean;
