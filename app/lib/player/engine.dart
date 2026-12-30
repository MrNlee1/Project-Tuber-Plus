import 'package:flutter/widgets.dart';

class EngineState {
  const EngineState({this.position = Duration.zero, this.duration = Duration.zero, this.playing = false, this.buffering = false, this.ended = false, this.error, this.title, this.session});
  final Duration position, duration;
  final bool playing, buffering, ended;
  final String? error;

  /// Tên do trình phát YouTube báo về.
  final String? title;

  /// Phiên phát sinh ra trạng thái này. Player bỏ qua trạng thái của phiên cũ.
  final String? session;
}

class MediaInfo {
  const MediaInfo({required this.id, required this.title, required this.artist, this.art, this.duration, this.session, this.audio = false, this.background = false, this.sound});
  final String id, title, artist;

  /// Chỉ có tiếng; và nội dung có quyền phát khi ứng dụng bị ẩn hoặc tắt màn hình.
  final bool audio, background;
  final String? art, session;

  /// Địa chỉ file tiếng riêng của video, để điện thoại phát tiếp khi tắt màn hình.
  final String? sound;
  final Duration? duration;
}

/// Lớp mỏng quanh trình phát của từng nền tảng. Chỉ Player được gọi vào đây.
abstract class Engine {
  void Function(EngineState)? onState;
  void Function(bool)? onPip;
  /// Cửa sổ nổi của trình duyệt vừa mở hoặc đóng.
  void Function()? onFloat;
  /// Trình duyệt chặn tự phát có tiếng.
  void Function()? onAutoplayBlocked;
  /// Nút bài trước (-1) và bài sau (1) của hệ điều hành hoặc tai nghe.
  void Function(int)? onSkip;
  /// true khi engine tự đổi mức chất lượng theo băng thông.
  bool get adaptive;
  bool get supportsPip;
  /// Đang giữ một nội dung. Hai engine không bao giờ cùng true sau khi chuyển xong.
  bool get loaded;
  /// Khung hình dời được sang Mini Player mà không tải lại.
  bool get floats => true;
  Future<void> open(String url, MediaInfo info, {Duration start = Duration.zero, bool loop = false});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration p);
  Future<void> setVolume(double v);
  Future<void> setRate(double r);
  Future<void> setSubtitle(String? url, String? label, String? lang);
  /// Hình đang ở cửa sổ nổi ngoài trang.
  bool get floating => false;
  Future<void> togglePip();
  Future<void> setFullscreen(bool on);
  /// Phụ đề do trình phát tự quản lý (YouTube).
  bool get captions => false;
  Future<void> toggleCaptions() async {}
  /// Phóng to khung hình ngay trong trang (YouTube). false: không hỗ trợ.
  bool expand() => false;
  Future<void> close();
  Widget view(BoxFit fit);
}
