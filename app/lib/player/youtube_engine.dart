import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'engine.dart';
import 'float.dart';

/// Windows chưa có WebView trong bộ plugin này nên mở thẳng YouTube.
bool get canEmbed => kIsWeb || defaultTargetPlatform != TargetPlatform.windows;

/// Với video ngắn, trình phát YouTube có lúc tự quay về đầu mà không báo "hết". Nhận ra khi vị trí nhảy từ sát cuối về sát đầu.
bool wrapped(Duration before, Duration now, Duration total) =>
    total > const Duration(seconds: 4) && before >= total - const Duration(milliseconds: 1500) && now < const Duration(milliseconds: 1500);

/// Trình phát nhúng chính thức của YouTube, dùng như một engine. Giữ nguyên điều khiển, phụ đề và quảng cáo của YouTube.
/// Cả ứng dụng chỉ có một trình phát này; đổi video thì nạp video khác vào chính nó.
class YouTubeEngine extends Engine {
  YoutubePlayerController? _c;
  final _subs = <StreamSubscription<Object?>>[];
  MediaInfo? _info;
  YoutubePlayerValue? _v;
  Duration _pos = Duration.zero, _dur = Duration.zero;
  bool _played = false, _wrapped = false;

  void _emit() {
    if (_floating) return;
    final i = _info, v = _v;
    if (i == null || v == null) return;
    final s = v.playerState, mine = v.metaData.videoId == i.id;
    onState?.call(EngineState(
      session: i.session, position: _pos, duration: _dur, title: mine && v.metaData.title.isNotEmpty ? v.metaData.title : null,
      playing: !_wrapped && (s == PlayerState.playing || _played && s == PlayerState.buffering), buffering: s == PlayerState.buffering,
      ended: _wrapped || _played && s == PlayerState.ended, // tín hiệu "hết" của video trước có thể tới muộn
      error: v.hasError ? 'YouTube không cho phát video này ở đây.' : null,
    ));
  }

  /// Trình phát YouTube tự bật phụ đề khi video cùng tiếng với giao diện, dù đã đặt cc_load_policy=0. Tắt một lần lúc video bắt đầu;
  /// sau đó nút CC của YouTube do người xem quyết định.
  void _captionsOff(YoutubePlayerController c, String? session) {
    void off() => c.webViewController.runJavaScript('player.unloadModule("captions");').ignore();
    off();
    Timer(const Duration(milliseconds: 900), () { if (_c == c && !_cc && _info?.session == session) off(); }); // phần phụ đề có thể nạp chậm hơn hình
  }

  /// Trên web, trang nhúng của gói phát chỉ hiểu lệnh có một tham số, nên seekTo(giây, true) của gói bị bỏ qua lặng lẽ.
  void _seek(YoutubePlayerController c, double s) => (kIsWeb ? c.webViewController.runJavaScript('player.seekTo($s);') : c.seekTo(seconds: s, allowSeekAhead: true)).ignore();

  /// Tự hỏi độ dài: gói phát hỏi độ dài và tên cùng lúc với cùng một mã theo mili giây nên câu trả lời có thể lẫn nhau, độ dài thành 0.
  Future<void> _length(YoutubePlayerController c, String? session) async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (_c != c || _info?.session != session) return;
      final d = await c.duration.timeout(const Duration(seconds: 2), onTimeout: () => 0).catchError((_) => 0.0);
      if (_c != c || _info?.session != session) return;
      if (d.isFinite && d > 0) { _dur = Duration(milliseconds: (d * 1000).round()); _emit(); return; }
    }
  }

  @override
  bool get adaptive => true;
  @override
  bool get supportsPip => Float.ok;

  // Cửa sổ nổi: một trình phát YouTube chính thức khác, còn trình phát trong trang tạm dừng cho tới khi cửa sổ đóng.
  bool _floating = false;
  String? _here; // video đang nạp trong trình phát của trang
  int _fState = -1;
  bool _handoff = false; // cửa sổ đang tải: khung trong trang phát tiếp cho tới khi cửa sổ có hình
  DateTime? _fPaused; // lúc người xem bấm dừng trong cửa sổ
  double? _vol; // null: người xem chưa chỉnh ở đây, để nguyên mức của YouTube
  bool _cc = false;
  @override
  bool get floating => _floating;

  void _onFloatMessage(Map<String, dynamic> m) {
    final i = _info;
    if (!_floating || i == null) return;
    if (m['error'] != null) { onState?.call(EngineState(session: i.session, position: _pos, duration: _dur, error: 'YouTube không cho phát video này ở đây.')); return; }
    if (m['id'] != i.id) return; // còn là trạng thái của video trước
    Duration at(String k) => Duration(milliseconds: ((m[k] as num) * 1000).round());
    final now = at('t');
    _fState = m['state'];
    if (_handoff) {
      if (_fState != 1) return;
      _handoff = false;
      _c?.pauseVideo().ignore();
      if ((_pos - now).inMilliseconds.abs() > 700) { Float.send('seekTo', _pos.inMilliseconds / 1000, true); return; }
    }
    _fPaused = _fState == 2 ? _fPaused ?? DateTime.now() : null;
    _dur = at('d');
    if (_fState == 1) _played = true;
    if (_played && !_wrapped && wrapped(_pos, now, _dur)) { _wrapped = true; Float.send('pauseVideo'); }
    if (_played) _pos = now;
    onState?.call(EngineState(session: i.session, position: _pos, duration: _dur, title: '${m['title']}'.isEmpty ? null : m['title'], playing: !_wrapped && (_fState == 1 || _played && _fState == 3), buffering: _fState == 3, ended: _wrapped || _played && _fState == 0));
  }

  void _onFloatClosed() {
    if (!_floating) return;
    _floating = false;
    final c = _c, i = _info, s = _pos.inMilliseconds / 1000, p = _fPaused;
    // Chỉ đứng yên khi người xem đã tự bấm dừng từ trước hoặc video đã hết; còn lại luôn phát tiếp, kể cả khi trình duyệt dừng video lúc đóng cửa sổ.
    final on = _fState != 0 && (p == null || DateTime.now().difference(p) < const Duration(milliseconds: 800));
    if (_handoff) { _handoff = false; onFloat?.call(); return; } // đóng trước khi cửa sổ kịp phát: khung trong trang vẫn đang phát
    if (c != null && i != null) {
      _played = on;
      if (_here != i.id) { (on ? c.loadVideoById(videoId: i.id, startSeconds: s) : c.cueVideoById(videoId: i.id, startSeconds: s)).ignore(); _here = i.id; }
      else { _seek(c, s); if (on) c.playVideo().ignore(); }
      _volume(c);
    }
    onFloat?.call();
  }
  @override
  bool get loaded => _c != null;
  @override
  bool get floats => kIsWeb;

  @override
  Future<void> open(String url, MediaInfo info, {Duration start = Duration.zero, bool loop = false}) async {
    _info = info;
    _played = _wrapped = false;
    _pos = start;
    _dur = Duration.zero;
    _v = null;
    final s = start.inMilliseconds / 1000, old = _c;
    _cc = false;
    if (_floating) { _fPaused = null; if (_handoff) { _handoff = false; _c?.pauseVideo().ignore(); } Float.send('loadVideoById', info.id, s); return; }
    _here = info.id;
    if (old != null) { unawaited(old.loadVideoById(videoId: info.id, startSeconds: s)); return; } // không chờ: iframe có thể chưa sẵn sàng
    final c = _c = YoutubePlayerController.fromVideoId(videoId: info.id, autoPlay: true, startSeconds: s, params: const YoutubePlayerParams(showFullscreenButton: true, interfaceLanguage: 'vi', captionLanguage: 'vi', enableCaption: false, videoStateUpdateInterval: 250));
    _subs
      ..add(c.listen((v) { if (_floating) { if (!_handoff && v.playerState == PlayerState.playing) c.pauseVideo().ignore(); return; } if (_v?.playerState == PlayerState.paused && v.playerState == PlayerState.playing) _wrapped = false; _v = v; if (v.playerState == PlayerState.playing && !_played) { _played = true; _captionsOff(c, _info?.session); _volume(c); unawaited(_length(c, _info?.session)); } _emit(); }))
      ..add(c.videoStateStream.listen((x) { if (_handoff) { _pos = x.position; return; } if (!_played || _floating) return; if (!_wrapped && wrapped(_pos, x.position, _dur)) { _wrapped = true; c.pauseVideo().ignore(); } _pos = x.position; _emit(); }));
  }

  @override
  Future<void> play() async { _wrapped = false; if (_floating) return Float.send('playVideo'); await _c?.playVideo(); }
  @override
  Future<void> pause() async { if (_floating) return Float.send('pauseVideo'); await _c?.pauseVideo(); }
  @override
  Future<void> seek(Duration p) async { _wrapped = false; _pos = p; if (_floating) return Float.send('seekTo', p.inMilliseconds / 1000, true); final c = _c; if (c != null) _seek(c, p.inMilliseconds / 1000); }
  @override
  Future<void> setVolume(double v) async { _vol = v; final c = _c; if (_floating) { if (v == 0) { Float.send('mute'); } else { Float.send('unMute'); Float.send('setVolume', (v * 100).round()); } return; } if (c != null) _volume(c); }
  void _volume(YoutubePlayerController c) { final v = _vol; if (v == null) return; if (v == 0) { c.mute().ignore(); } else { c.unMute().ignore(); c.setVolume((v * 100).round()).ignore(); }
    if (!_cc) _captionsOff(c, _info?.session); // YouTube tự bật phụ đề khi tắt tiếng
  }

  /// Bật, tắt phụ đề bằng chính mô-đun phụ đề của YouTube. Video không có phụ đề thì YouTube không hiện gì.
  @override
  bool get captions => _cc;
  @override
  Future<void> toggleCaptions() async {
    _cc = !_cc;
    final f = _cc ? 'loadModule' : 'unloadModule';
    _floating ? Float.send(f, 'captions') : _c?.webViewController.runJavaScript('player.$f("captions");').ignore();
  }
  @override
  Future<void> setRate(double r) async { if (_floating) return Float.send('setPlaybackRate', r); await _c?.setPlaybackRate(r); }
  @override
  Future<void> setSubtitle(String? url, String? label, String? lang) async {/* phụ đề do trình phát YouTube quản lý */}
  @override
  Future<void> togglePip() async {
    if (_floating) return Float.close();
    final c = _c, i = _info;
    if (c == null || i == null) return;
    final playing = _played;
    await Float.open(i.id, _pos.inMilliseconds / 1000, _vol == 0, _onFloatMessage, _onFloatClosed);
    if (_c != c) return Float.close(); // đã đóng trong lúc chờ
    _floating = true;
    _fState = 3;
    _fPaused = null;
    _handoff = playing;
    if (_info!.id != i.id) Float.send('loadVideoById', _info!.id, 0);
    if (_info!.id != i.id || !_handoff) { _handoff = false; c.pauseVideo().ignore(); }
    onFloat?.call();
  }
  @override
  Future<void> setFullscreen(bool on) async {}
  @override
  bool expand() => !_floating && Float.full();
  @override
  Future<void> close() async {
    if (_floating) { _floating = _handoff = false; Float.close(); }
    final c = _c;
    _c = null;
    _info = _v = null;
    for (final s in _subs) { s.cancel().ignore(); }
    _subs.clear();
    c?.close().ignore();
  }

  @override
  Widget view(BoxFit fit) { final c = _c; return c == null ? const SizedBox() : YoutubePlayer(key: ObjectKey(c), controller: c, aspectRatio: 16 / 9); }
}
