import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../api.dart';
import '../models.dart';
import 'engine.dart';
import 'youtube_engine.dart';

/// Bộ phát chung duy nhất: kho TuBer Plus, YouTube và file trên máy đều phát qua đây.
/// Trang xem, Mini Player, toàn màn hình, PiP, KTV, Video ngắn chỉ quan sát và ra lệnh, không giữ trình phát riêng.
class Player extends ChangeNotifier with WidgetsBindingObserver {
  Player(this.native, this.api, {this.yt}) : engine = native {
    for (final e in [native, ?yt]) {
      e.onState = (s) { if (e == engine && session != null && (s.session == null || s.session == session)) _onState(s); };
      e.onSkip = (d) => onSkip?.call(d);
      e.onFloat = notifyListeners;
    }
    native.onPip = (on) { pip = on; notifyListeners(); };
    native.onAutoplayBlocked = () { muted = true; native.setVolume(0); native.play(); notifyListeners(); };
    WidgetsBinding.instance.addObserver(this);
  }
  final Engine native;
  final Engine? yt;
  final Api api;

  /// Engine của phiên hiện tại.
  Engine engine;

  /// Mã phiên phát hiện tại, đổi mỗi lần mở nội dung khác; null khi không phát gì.
  String? session;
  static int _count = 0;

  /// Số engine đang giữ nội dung. Ngoài lúc chuyển nguồn, luôn là 0 hoặc 1.
  int get activeSessions => [native, ?yt].where((e) => e.loaded).length;

  /// Trang đang tự điều khiển việc chuyển bài ('ktv', 'shorts'); null là chế độ thường.
  String? owner;
  void setOwner(String? o) { if (owner != o) { owner = o; notifyListeners(); } }

  void Function(int)? onSkip;
  void Function(String)? onNotice;

  /// Ghi tiến độ xem cho nguồn không có phiên xem trên máy chủ, hoặc khi mất mạng.
  void Function(VideoDetail v, double positionS)? onProgress;

  /// Mỗi 10 giây và mỗi khi dừng, đóng, ẩn ứng dụng.
  VoidCallback? onTick;

  VideoDetail? video;
  EngineState state = const EngineState();
  double volume = 1, rate = 1;
  bool muted = false, pip = false, fullscreen = false;
  String? quality; // null = Tự động
  Subtitle? subtitle;

  /// Ngôn ngữ phụ đề chọn gần nhất. Chỉ dùng khi người dùng bật phụ đề, không tự bật cho video sau.
  String? subLang;
  void Function(String?)? onSubLang;

  /// Chỉ cập nhật vị trí, để không dựng lại cả cây widget 4 lần mỗi giây.
  final position = ValueNotifier(Duration.zero);

  String? _view;
  final _watch = Stopwatch();
  Timer? _tick;

  bool isCurrent(String id) => video?.id == id;

  /// Lệnh mở/đóng chạy lần lượt: bấm liên tiếp nhiều video cũng không có hai nguồn cùng phát.
  Future<void> _ops = Future.value();
  Future<void> _serial(Future<void> Function() f) { final r = _ops.then((_) => f()); _ops = r.catchError((Object _) {}); return r; }

  String _urlFor(VideoDetail v) {
    if (v.youtube) return v.id;
    if (quality != null) { for (final r in v.renditions) { if (r.name == quality) return r.url; } }
    if (engine.adaptive || v.renditions.isEmpty) return v.hlsUrl!;
    // Engine gốc không tự đổi mức theo mạng: "Tự động" chọn 720p, hoặc mức cao nhất thấp hơn.
    return v.renditions.firstWhere((r) => (int.tryParse(r.name.replaceAll('p', '')) ?? 0) <= 720, orElse: () => v.renditions.last).url;
  }
  MediaInfo _info(VideoDetail v, Duration? d) => MediaInfo(id: v.id, title: v.title, artist: v.channel.name, art: v.thumb, duration: d, session: session, audio: v.kind == 'audio', background: v.background, sound: v.background ? v.audioUrl : null);

  Future<void> open(VideoDetail v, {bool loop = false, bool resume = true}) async {
    if (v.youtube ? yt == null || !canEmbed : v.hlsUrl == null) return;
    if (isCurrent(v.id) && state.error == null) { if (!state.playing) await engine.play(); return; }
    _flush();
    final prev = engine, id = session = '${DateTime.now().millisecondsSinceEpoch}-${++_count}';
    engine = v.youtube ? yt! : native;
    video = v;
    _view = null;
    subtitle = null;
    if (!v.renditions.any((r) => r.name == quality)) quality = null;
    state = const EngineState(buffering: true);
    final d = v.durationS ?? 0, p = resume && v.positionS > 5 && (d == 0 || v.positionS < d * .95) ? v.positionS : 0.0, start = Duration(milliseconds: (p * 1000).round());
    position.value = start;
    if (v.youtube && fullscreen) setFullscreen(false); // YouTube có nút toàn màn hình riêng
    notifyListeners();
    final now = engine;
    await _serial(() async {
      if (prev != now) await prev.close();
      if (id != session) return;
      await now.open(_urlFor(v), _info(v, Duration(milliseconds: (d * 1000).round())), start: start, loop: loop);
      if (id != session || v.youtube) return;
      await now.setVolume(muted ? 0 : volume);
      if (rate != 1) await now.setRate(rate);
    });
    if (id != session) return;
    notifyListeners(); // khung YouTube chỉ có sau khi engine mở
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 10), (_) => _flush());
    if (v.source != 'tuber') return;
    try {
      final s = await api.post('/videos/${v.id}/play');
      if (id == session) _view = s['sessionId'];
    } catch (_) {/* vẫn xem được, chỉ không ghi lịch sử */}
  }

  void _onState(EngineState s) {
    final structural = s.playing != state.playing || s.buffering != state.buffering || s.duration != state.duration || s.ended != state.ended || s.error != state.error || s.title != state.title;
    state = s;
    position.value = s.position;
    s.playing && !s.buffering ? _watch.start() : _watch.stop();
    if (structural) { if (!s.playing) _flush(); notifyListeners(); }
  }

  /// Gửi thời gian xem thật. Server tự kiểm tra lại, không tin số liệu này tuyệt đối.
  Future<void> _flush() async {
    onTick?.call();
    final v = video, s = _view, sec = _watch.elapsedMilliseconds / 1000, pos = position.value.inMilliseconds / 1000;
    if (v == null || sec < 1) return;
    if (v.source != 'tuber') { _watch.reset(); onProgress?.call(v, pos); return; }
    if (s == null) return;
    _watch.reset();
    try { await api.post('/videos/${v.id}/progress', {'sessionId': s, 'positionS': pos, 'watchedDeltaS': sec}); }
    on ApiError catch (e) { if (e.status == 0) onProgress?.call(v, pos); }
    catch (_) {}
  }

  /// Thử lại sau lỗi, tiếp từ chỗ đang xem.
  Future<void> retry() async {
    final v = video, at = position.value.inMilliseconds / 1000;
    if (v == null) return;
    await close();
    v.positionS = at;
    await open(v);
  }

  Future<void> toggle() async { if (session != null) await (state.playing ? engine.pause() : engine.play()); }
  Future<void> seek(Duration p) async {
    final max = state.duration;
    final t = p < Duration.zero ? Duration.zero : (max > Duration.zero && p > max ? max : p);
    position.value = t;
    await engine.seek(t);
  }
  Future<void> seekBy(int s) => seek(position.value + Duration(seconds: s));
  Future<void> replay() async { await seek(Duration.zero); await engine.play(); }
  void setVolume(double v) { volume = v; muted = v == 0; engine.setVolume(v); notifyListeners(); }
  void toggleMute() { muted = !muted; if (!muted && volume == 0) volume = 1; engine.setVolume(muted ? 0 : volume); notifyListeners(); }
  void setRate(double r) { rate = r; engine.setRate(r); notifyListeners(); }
  void setSubtitle(Subtitle? s, {bool remember = true}) {
    subtitle = s;
    engine.setSubtitle(s?.url, s?.label, s?.lang);
    if (s != null && remember && s.lang != subLang) { subLang = s.lang; onSubLang?.call(subLang); }
    notifyListeners();
  }
  /// Bật bằng ngôn ngữ ưu tiên nếu có. Trả về false khi video không có phụ đề.
  bool toggleSubtitle() {
    final all = video?.subtitles ?? const <Subtitle>[];
    if (subtitle != null) { setSubtitle(null); return true; }
    if (all.isEmpty) return false;
    setSubtitle(all.firstWhere((s) => s.lang == subLang, orElse: () => all.first), remember: false);
    return true;
  }
  Future<void> setQuality(String? q) async {
    final v = video, id = session, e = engine;
    if (v == null || q == quality) return;
    quality = q;
    notifyListeners();
    final sub = subtitle, at = position.value;
    await _serial(() async {
      if (id != session) return;
      await e.open(_urlFor(v), _info(v, state.duration), start: at);
      await e.setVolume(muted ? 0 : volume);
      if (rate != 1) await e.setRate(rate);
      if (sub != null && id == session) await e.setSubtitle(sub.url, sub.label, sub.lang);
    });
  }
  bool get canFloat => kIsWeb && video != null && video!.kind != 'audio' && engine.supportsPip;
  Future<void> toggleFloat() async { try { await engine.togglePip(); } catch (_) { onNotice?.call('Trình duyệt chưa cho mở cửa sổ nổi. Hãy bấm phát video rồi thử lại.'); } }

  /// Trình duyệt máy tính: sang tab khác thì trang vẫn mở, video phát tiếp như mọi trang web. Điện thoại và ứng dụng cài đặt: theo quyền phát nền của nội dung.
  static bool get staysOpen => kIsWeb && !const {TargetPlatform.android, TargetPlatform.iOS}.contains(defaultTargetPlatform);
  void setFullscreen(bool on) { fullscreen = on; native.setFullscreen(on); notifyListeners(); }

  String? _ytHidden;
  bool _toldYt = false;

  // Hẹn giờ tắt
  Timer? _sleep;
  DateTime? sleepAt;
  bool sleepAtEnd = false;
  void setSleep(Duration? d, {bool atEnd = false}) {
    _sleep?.cancel();
    _sleep = null;
    sleepAtEnd = atEnd;
    sleepAt = d == null ? null : DateTime.now().add(d);
    if (d != null) _sleep = Timer(d, () { sleepAt = null; if (state.playing) engine.pause(); onNotice?.call('Đã dừng phát theo hẹn giờ'); notifyListeners(); });
    notifyListeners();
  }
  /// Hết video: true nếu người dùng hẹn dừng ở đây.
  bool takeSleepAtEnd() { if (!sleepAtEnd) return false; sleepAtEnd = false; onNotice?.call('Đã dừng phát theo hẹn giờ'); notifyListeners(); return true; }

  Future<void> close() async {
    if (video == null) return;
    final saved = _flush();
    _tick?.cancel();
    _watch..stop()..reset();
    video = null;
    session = _view = null;
    if (fullscreen) setFullscreen(false);
    state = const EngineState();
    position.value = Duration.zero;
    notifyListeners();
    final e = engine;
    await _serial(() async { if (session == null) await e.close(); });
    await saved; // danh sách tải lại phải thấy vị trí mới nhất
    api.revision.value++;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // YouTube không cho phát nền: nói rõ một lần, để người dùng không tưởng ứng dụng lỗi.
      if (_ytHidden != null && _ytHidden == session && !_toldYt) { _toldYt = true; onNotice?.call('YouTube không cho phát khi tắt màn hình hoặc ẩn ứng dụng. Nội dung trong kho và File trên máy vẫn phát tiếp.'); }
      _ytHidden = null;
      return;
    }
    if (video?.youtube == true && this.state.playing && !staysOpen) _ytHidden = session;
    _flush();
    // Nội dung không có quyền phát nền thì dừng khi app ẩn. YouTube không cho phát nền: trên web trình duyệt và trình phát của YouTube tự lo, trong ứng dụng cài đặt thì dừng ở đây.
    final v = video;
    if (state != AppLifecycleState.inactive && v != null && !(v.youtube ? kIsWeb : v.background) && !staysOpen && !pip && this.state.playing) engine.pause();
  }
}
