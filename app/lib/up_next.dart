import 'package:flutter/widgets.dart';

import 'app_state.dart';
import 'models.dart';
import 'sync.dart';

/// Tự động chuyển sang video sau, dùng chung cho video dài, video ngắn và YouTube.
final autoNext = ValueNotifier(true);
Future<void> setAutoNext(bool on) async { autoNext.value = on; Lib.setting('autoNext', on); await api.store.write('autoNext', on ? 'on' : 'off'); }
Future<void> loadAutoNext() async { if (await api.store.read('autoNext') == 'off') autoNext.value = false; }

/// Không chuyển trang khi người dùng đang gõ (ví dụ đang viết bình luận).
bool get typing => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

/// Hết video: hàng đợi trước, hết hàng đợi mới tới video liên quan chưa xem trong lượt này.
/// Chạy cả khi đang ở Mini Player, PiP hoặc toàn màn hình. KTV và Video ngắn tự lo phần của mình.
class UpNext extends ChangeNotifier {
  final _seen = <String>[]; // cũ nhất đứng đầu
  bool _armed = false;
  String? _id, _failed;
  Future<List<Video>>? _loading;

  /// Video liên quan của video đang phát.
  List<Video> related = const [];

  /// Vài video vừa xem trong lượt này, cũ trước, không gồm video đang phát.
  final _trail = <Video>[];
  List<Video> get trail => [for (final v in _trail) if (v.id != player.video?.id) v];

  /// Video liên quan theo đúng thứ tự sẽ phát: chưa xem trước, đã xem sau.
  List<Video> get upcoming {
    final past = {for (final v in trail) v.id};
    return [for (final v in related) if (!_seen.contains(v.id)) v, for (final v in [...related]..sort((a, b) => _seen.indexOf(a.id) - _seen.indexOf(b.id))) if (_seen.contains(v.id) && !past.contains(v.id) && v.id != player.video?.id) v];
  }

  /// Người dùng bấm hủy video sắp phát, chỉ tính cho lần này.
  bool cancelled = false;
  void cancel() { cancelled = true; notifyListeners(); }
  void uncancel() { cancelled = false; notifyListeners(); }

  /// Video sẽ phát khi video hiện tại hết; null nếu sẽ dừng.
  Video? get next => !autoNext.value || cancelled ? null : queue.upcoming ?? _pick();
  Video? _pick() => related.isEmpty ? null : related.where((v) => !_seen.contains(v.id)).firstOrNull ?? ([...related]..sort((a, b) => _seen.indexOf(a.id) - _seen.indexOf(b.id))).first;

  /// Khung giao diện đổi trang nếu đang ở trang xem của video cũ.
  void Function(Video from, Video to)? onMove;

  void onPlayer() {
    final v = player.video, s = player.state;
    if (v == null) { _armed = false; _id = null; return; }
    if (player.owner != null) { _id = null; return; }
    if (_id != v.id) { _id = v.id; _armed = cancelled = false; _prepare(v); }
    if (s.playing) { _armed = true; queue.playbackOk(); }
    if (s.error != null && _failed != player.session) { _failed = player.session; queue.playbackFailed(s.error!); return; }
    if (!_armed || !s.ended) return;
    _armed = false;
    _ended(v);
  }

  Future<void> _prepare(VideoDetail v) async {
    _seen..remove(v.id)..add(v.id);
    _trail..removeWhere((x) => x.id == v.id)..add(v);
    if (_trail.length > 6) _trail.removeAt(0);
    related = const [];
    Future.microtask(notifyListeners);
    final f = _loading = relatedTo(v);
    final r = await f;
    if (f == _loading) { related = r; notifyListeners(); }
  }

  Future<void> _ended(VideoDetail v) async {
    if (player.takeSleepAtEnd()) return;
    if (queue.repeat == Repeat.one && queue.active) return player.replay();
    if (!autoNext.value || cancelled || typing) return;
    if (await queue.next(auto: true)) return;
    await _loading; // video rất ngắn có thể hết trước khi có danh sách liên quan
    final to = _pick();
    if (to == null) return; // không có video liên quan thì dừng, không nhảy sang video lạ
    try {
      final d = await resolveVideo(to);
      if (!player.isCurrent(v.id) || !player.state.ended) return; // người dùng đã tự xem lại hoặc chọn video khác
      onMove?.call(v, d);
      await player.open(d, resume: false);
    } catch (_) {/* mất mạng: đứng yên ở video vừa hết, vẫn bấm xem lại được */}
  }
}

/// Máy chủ đã lọc video YouTube: cùng kênh hoặc trùng chủ đề. File trên máy không có video liên quan.
Future<List<Video>> relatedTo(Video v) async {
  try {
    return switch (v.source) { 'tuber' => await relatedInLibrary(v.id), 'youtube' => await api.videos('/youtube/related', {'id': v.id}), _ => const [] };
  } catch (_) { return const []; }
}

/// Video YouTube liên quan cho trang Video ngắn, bỏ những video đã xem trong lượt này.
class YouTubeRelated {
  final _seen = <String>{};
  Future<List<Video>> after(String id) async {
    _seen.add(id);
    try { return [for (final v in await api.videos('/youtube/related', {'id': id})) if (!_seen.contains(v.id)) v]; } catch (_) { return const []; }
  }
}

/// Video trong kho, cùng loại, liên quan với [id]; rỗng nếu không có.
Future<List<Video>> relatedInLibrary(String id) async => [for (final v in await api.videos('/videos/$id/related', {'limit': 24})) if (v.id != id && v.reason == 'related') v];
