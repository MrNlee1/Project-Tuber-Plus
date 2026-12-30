import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'models.dart';
import 'player/youtube_engine.dart';

/// Lấy mã video từ liên kết YouTube người dùng dán vào; null nếu không phải liên kết YouTube.
String? youtubeId(String text) {
  final u = Uri.tryParse(text.trim());
  if (u == null || !(u.isScheme('https') || u.isScheme('http'))) return null;
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|music)\.'), ''), seg = u.pathSegments;
  final id = host == 'youtu.be' ? seg.firstOrNull : host != 'youtube.com' ? null : seg.firstOrNull == 'watch' ? u.queryParameters['v'] : const {'shorts', 'embed', 'live'}.contains(seg.firstOrNull) ? seg.elementAtOrNull(1) : null;
  return id != null && RegExp(r'^[\w-]{11}$').hasMatch(id) ? id : null;
}

/// Thêm "karaoke" vào từ khóa YouTube nếu người dùng chưa gõ.
String karaokeQuery(String q) => RegExp('karaoke|beat|instrumental', caseSensitive: false).hasMatch(q) ? q.trim() : '${q.trim()} karaoke';

/// Hàng chờ hát. Chỉ tự chuyển bài khi trang KTV đang mở, để YouTube không bao giờ phát ngầm.
class Ktv extends ChangeNotifier {
  Video? current;
  final queue = <Video>[];
  bool big = false, active = false;
  String? error;

  /// Tên thật do trình phát YouTube báo về; cần cho bài thêm bằng liên kết.
  String? title;
  void setTitle(String t) { if (t.isNotEmpty && t != title) { title = t; notifyListeners(); } }

  int _gen = 0;
  bool _ready = false, _restored = false;

  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    try {
      final j = jsonDecode(await api.store.read('ktv') ?? '[]') as List;
      queue.addAll([for (final x in j) Video.of(x)]);
      if (queue.isNotEmpty) notifyListeners();
    } catch (_) {/* dữ liệu cũ hỏng: bắt đầu với hàng chờ trống */}
  }

  void _changed() {
    notifyListeners();
    api.store.write('ktv', jsonEncode([for (final v in queue) {'id': v.id, 'title': v.title, 'source': v.youtube ? 'youtube' : 'tuber', 'durationS': v.durationS, 'url': v.url, 'channel': {'id': v.channel.id, 'name': v.channel.name}}])).ignore();
  }

  void add(Video v) { if (current == null) { play(v); } else { queue.add(v); _changed(); } }
  void playFromQueue(int i) => play(queue.removeAt(i));
  void removeAt(int i) { queue.removeAt(i); _changed(); }
  void prioritize(int i) { queue.insert(0, queue.removeAt(i)); _changed(); }
  void clear() { queue.clear(); _changed(); }
  void setBig(bool on) { big = on; player.engine.setFullscreen(on); notifyListeners(); }

  Future<void> next() async {
    if (queue.isNotEmpty) return play(queue.removeAt(0));
    _gen++;
    current = null;
    error = title = null;
    _changed();
    await player.close();
  }

  /// Đang xem video khác: để bài dở về đầu hàng chờ, không ngắt video đó.
  void park() { final c = current; if (c == null) return; _gen++; current = null; error = title = null; queue.insert(0, c); _changed(); }

  void replay() {
    if (current == null) return;
    if (player.isCurrent(current!.id)) player.replay();
    notifyListeners();
  }

  Future<void> play(Video v) async {
    final gen = ++_gen;
    current = v;
    error = title = null;
    _ready = false;
    _changed();
    if (active) player.setOwner('ktv');
    if (v.youtube && !canEmbed) return player.close(); // Windows: mở YouTube ở bên ngoài
    try {
      final d = await resolveVideo(v);
      if (gen != _gen) return;
      if (!d.playable) throw StateError('chưa có luồng phát');
      if (player.isCurrent(d.id)) await player.seek(Duration.zero);
      await player.open(d, resume: false);
      if (gen != _gen) return;
      if (d.subtitles.isNotEmpty) player.setSubtitle(d.subtitles.first, remember: false); // phụ đề là lời bài hát
      _ready = true;
    } catch (_) {
      if (gen != _gen) return;
      error = 'Không mở được bài này. Hãy chuyển bài khác.';
      notifyListeners();
    }
  }

  /// Gọi khi trình phát của ứng dụng đổi trạng thái.
  void onPlayer() {
    final c = current;
    if (!active || c == null || !player.isCurrent(c.id)) return;
    if (c.youtube && player.state.title != null) setTitle(player.state.title!);
    if (c.youtube && player.state.error != null && error == null) { error = player.state.error; notifyListeners(); }
    if (_ready && player.state.ended) { _ready = false; if (!player.takeSleepAtEnd()) next(); }
  }
}
