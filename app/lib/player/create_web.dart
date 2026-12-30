import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'engine.dart';

Future<Engine> createEngine() async => WebEngine();

@JS('Hls')
extension type _Hls._(JSObject _) implements JSObject {
  external factory _Hls(_HlsConfig c);
  external static bool isSupported();
  external void loadSource(String url);
  external void attachMedia(web.HTMLMediaElement el);
  external void on(String event, JSFunction f);
  external void destroy();
}
extension type _HlsConfig._(JSObject _) implements JSObject { external factory _HlsConfig({double startPosition, bool capLevelToPlayerSize}); }
extension type _HlsError._(JSObject _) implements JSObject { external bool get fatal; }

/// Thẻ <video> chuẩn + hls.js đóng gói sẵn (web/hls.min.js); Safari dùng HLS có sẵn.
class WebEngine extends Engine {
  WebEngine() {
    _audio..crossOrigin = 'anonymous'..preload = 'auto';
    _audio.style.display = 'none';
    web.document.body?.append(_audio);
    _video..playsInline = true..crossOrigin = 'anonymous'..preload = 'auto';
    _video.style..width = '100%'..height = '100%'..backgroundColor = 'black'..setProperty('pointer-events', 'none');
    ui_web.platformViewRegistry.registerViewFactory('tuber-video', (int _, {Object? params}) {
      final box = web.HTMLDivElement();
      box.style..width = '100%'..height = '100%';
      _video.style.objectFit = '$params';
      // Dời thẻ video sang khung mới làm trình duyệt tạm dừng; phát tiếp nếu trước đó đang phát.
      final was = !_video.paused;
      _moving = true;
      box.append(_video);
      Timer(const Duration(milliseconds: 80), () { if (was && _el == _video && _video.paused) play(); });
      Timer(const Duration(milliseconds: 300), () { _moving = false; _emit(); });
      return box;
    });
    for (final e in ['timeupdate', 'durationchange', 'play', 'playing', 'pause', 'waiting', 'seeked', 'ended', 'canplay']) {
      for (final x in <web.HTMLMediaElement>[_video, _audio]) { x.addEventListener(e, ((web.Event _) { if (x == _audio) _follow(); if (!_moving && _el == x) _emit(); }).toJS); }
    }
    for (final x in <web.HTMLMediaElement>[_video, _audio]) { x.addEventListener('error', ((web.Event _) { if (_pair) { if (x == _audio) { _alone(); play(); } else { _stale = true; } return; } if (_info != null && _el == x) { _error = _el.src.startsWith('blob:') && _hls == null ? 'Không đọc được file. File có thể đã bị xóa, đổi chỗ, hoặc trình duyệt không hỗ trợ định dạng này.' : 'Không phát được video này'; _emit(); } }).toJS); }
    final ms = web.window.navigator.mediaSession;
    void act(String a, void Function() f) { try { ms.setActionHandler(a, ((JSAny? _) => f()).toJS); } catch (_) {} }
    act('play', play);
    // Trình duyệt hỗ trợ sẽ tự gọi khi người dùng sang tab khác trong lúc video đang phát.
    act('enterpictureinpicture', () { if (_info != null && (_pair || _el == _video) && _video.videoWidth > 0) _video.requestPictureInPicture().toDart.ignore(); });
    _video.addEventListener('enterpictureinpicture', ((web.Event _) => onFloat?.call()).toJS);
    // Bấm X ở cửa sổ nổi thì trình duyệt dừng video ngay lúc đó; phát tiếp trong trang. Người xem đã tự dừng từ trước thì để yên.
    _video.addEventListener('pause', ((web.Event _) { _pausedAt = DateTime.now(); }).toJS);
    _video.addEventListener('leavepictureinpicture', ((web.Event _) {
      final at = DateTime.now(), was = !_video.paused;
      Timer(const Duration(milliseconds: 150), () { if (_info != null && _el == _video && _video.paused && !_video.ended && (was || at.difference(_pausedAt).inMilliseconds < 500)) play(); });
      onFloat?.call();
    }).toJS);
    act('pause', pause);
    act('seekbackward', () => _el.currentTime -= 10);
    act('seekforward', () => _el.currentTime += 10);
    act('previoustrack', () => onSkip?.call(-1));
    act('nexttrack', () => onSkip?.call(1));
    web.document.addEventListener('visibilitychange', ((web.Event _) { _hidden ? _hide() : _show(); }).toJS);
    // iPhone chỉ cho thẻ tiếng tự phát về sau nếu nó từng được phát trong một lần chạm.
    if (_phone) web.document.addEventListener('touchend', ((web.Event _) { if (_info == null || _el == _video) { _audio.src = _silence; _audio.play().toDart.then((_) { if (_el == _video) _audio.pause(); }).ignore(); } }).toJS, web.AddEventListenerOptions(once: true, capture: true));
  }
  final _video = web.HTMLVideoElement();

  /// Thẻ chỉ có tiếng: trình duyệt điện thoại dừng thẻ video khi ẩn trang hoặc tắt màn hình, còn thẻ này vẫn chạy.
  /// Dùng cho nhạc, và cho video có quyền phát nền trong lúc trang bị ẩn. Không liên quan tới YouTube.
  final web.HTMLMediaElement _audio = web.document.createElement('audio') as web.HTMLMediaElement;
  late web.HTMLMediaElement _el = _video;
  static final _phone = RegExp('Android|iPhone|iPad|iPod').hasMatch(web.window.navigator.userAgent) || web.window.navigator.userAgent.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1;
  static const _silence = 'data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQAAAAA=';
  /// Điện thoại: tiếng chạy ở thẻ tiếng ngay từ đầu, hình câm chạy theo. Tắt màn hình thì chỉ hình dừng, không phải chuyển gì.
  bool _pair = false;
  String? _sound;
  bool _stale = false; // hình cần tải lại khi mở màn hình
  DateTime _fixedAt = DateTime(0);

  void _follow() {
    if (!_pair || _moving) return;
    if (_hidden && web.document.pictureInPictureElement == null) { if (!_video.paused) _video.pause(); return; }
    if (_stale) { _stale = false; _load(_video, _url!, _audio.currentTime); }
    if (_audio.paused) { if (!_video.paused) _video.pause(); } else if (_video.paused && !(_video.ended && _audio.currentTime > 1)) { _video.play().toDart.ignore(); }
    final now = DateTime.now();
    if (!_video.seeking && _video.readyState > 0 && (_video.currentTime - _audio.currentTime).abs() > .3 && now.difference(_fixedAt).inMilliseconds > 1200) { _fixedAt = now; _video.currentTime = _audio.currentTime; }
  }

  /// Bỏ thẻ tiếng, để thẻ video tự phát tiếng (file tiếng lỗi, hoặc trình duyệt chặn tự phát có tiếng).
  void _alone() {
    if (!_pair) return;
    _pair = false;
    if (_audio.currentTime > 0) _video.currentTime = _audio.currentTime;
    _video..volume = _audio.volume..muted = _audio.muted;
    _audio.pause();
    _el = _video;
  }

  bool get _hidden => web.document.visibilityState == 'hidden';
  String? _url;

  /// Trang vừa ẩn. Có trình duyệt chỉ cần phát lại là được; không được thì chuyển sang thẻ tiếng, đúng chỗ đang nghe.
  void _hide() {
    final i = _info;
    if (_pair) { _follow(); return; }
    if (!_phone || i == null || !i.background || _byUser || _el == _audio || _video.paused && DateTime.now().difference(_pausedAt).inMilliseconds > 400 || _video.ended || web.document.pictureInPictureElement != null) return;
    final from = _video.currentTime;
    void again() { if (_hidden && _info == i && _el == _video && _video.paused && !_video.ended) _video.play().toDart.ignore(); }
    again();
    for (final ms in const [60, 250]) { Timer(Duration(milliseconds: ms), again); }
    Timer(const Duration(milliseconds: 900), () { if (_hidden && _info == i && _el == _video && (_video.paused || _video.currentTime < from + .3) && !_byUser) _swap(_audio); });
  }
  void _show() { if (_pair) { _fixedAt = DateTime(0); _follow(); return; } final i = _info; if (i != null && _el == _audio && !i.audio) _swap(_video); }

  /// Dời nội dung đang phát sang thẻ kia, giữ vị trí, âm lượng, tốc độ.
  void _swap(web.HTMLMediaElement to) {
    final old = _el, at = old.currentTime, on = to == _audio || !old.paused, url = _url;
    if (url == null || old == to) return;
    old.pause();
    to..volume = old.volume..muted = old.muted..loop = old.loop;
    _el = to;
    _load(to, url, at);
    to..defaultPlaybackRate = old.playbackRate..playbackRate = old.playbackRate;
    if (on) play();
    if (to == _video) { final all = [..._tracks]; _tracks.clear(); for (final t in all) { t(); } }
  }
  final _tracks = <void Function()>[];
  bool _byUser = false; // người nghe tự bấm dừng ở màn hình khóa
  _Hls? _hls;
  MediaInfo? _info;
  String? _error;
  bool _moving = false;
  DateTime _pausedAt = DateTime(0);

  Duration _d(num s) => s.isFinite ? Duration(milliseconds: (s * 1000).round()) : Duration.zero;
  void _emit() {
    if (_info == null) return;
    onState?.call(EngineState(position: _d(_el.currentTime), duration: _d(_el.duration), playing: !_el.paused && !_el.ended, buffering: !_el.paused && _el.readyState < 3, ended: _el.ended, error: _error, session: _info!.session));
    web.window.navigator.mediaSession.playbackState = _el.paused ? 'paused' : 'playing';
  }

  @override
  bool get adaptive => true;
  @override
  bool get supportsPip => web.document.pictureInPictureEnabled;
  @override
  bool get floating => web.document.pictureInPictureElement != null;

  @override
  Future<void> open(String url, MediaInfo info, {Duration start = Duration.zero, bool loop = false}) async {
    _info = info;
    _url = url;
    _error = null;
    _byUser = false;
    _clearTracks();
    final had = _pair;
    _sound = _phone && info.background && !info.audio ? info.sound ?? (url.startsWith('blob:') ? url : null) : null;
    _pair = _sound != null;
    _stale = false;
    final next = info.audio || _pair || _phone && info.background && _hidden ? _audio : _video, old = _el;
    if (next != old) { old.pause(); next..volume = old.volume..muted = old.muted; _el = next; }
    final other = next == _audio ? _video : _audio;
    if (!_pair && (next != old || had)) other..pause()..removeAttribute('src')..load();
    _video.loop = _audio.loop = loop;
    final at = start.inMilliseconds / 1000;
    if (_pair) {
      _video.muted = true;
      _load(_audio, _sound!, at);
      if (_hidden) { _stale = true; } else { _load(_video, url, at); }
    } else {
      _load(_el, url, at);
    }
    web.window.navigator.mediaSession.metadata = web.MediaMetadata(web.MediaMetadataInit(title: info.title, artist: info.artist, artwork: [if (info.art != null) web.MediaImage(src: info.art!)].toJS));
    unawaited(play()); // không chờ: video khác có thể thay vào trước khi tải xong
  }

  void _load(web.HTMLMediaElement el, String url, double s) {
    final file = url.startsWith('blob:') || el == _audio && (url == _sound || (_info?.audio ?? false) && !url.contains('.m3u8'));
    if (!file || el == _video) { _hls?.destroy(); _hls = null; }
    if (file) {
      el.src = url;
      if (s > 0) el.addEventListener('loadedmetadata', ((web.Event _) { el.currentTime = s; }).toJS, web.AddEventListenerOptions(once: true));
    } else if (_Hls.isSupported()) {
      final h = _hls = _Hls(_HlsConfig(startPosition: s > 0 ? s : -1, capLevelToPlayerSize: true));
      h.on('hlsError', ((JSAny? _, _HlsError d) { if (d.fatal && _pair) { _stale = true; } else if (d.fatal) { _error = 'Mất kết nối tới video. Hãy thử lại.'; _emit(); } }).toJS);
      h.loadSource(url);
      h.attachMedia(el);
    } else {
      el.src = url;
      if (s > 0) el.addEventListener('loadedmetadata', ((web.Event _) { el.currentTime = s; }).toJS, web.AddEventListenerOptions(once: true));
    }
  }

  @override
  bool get loaded => _info != null;
  @override
  Future<void> play() async {
    _byUser = false;
    final id = _info?.session;
    if (_pair && !_hidden) _video.play().toDart.ignore();
    try { await _el.play().toDart; } catch (e) {
      if (id != _info?.session || !'$e'.contains('NotAllowed') || _el.muted) return;
      _alone();
      onAutoplayBlocked?.call();
    }
  }
  @override
  Future<void> pause() async { _byUser = true; _el.pause(); if (_pair) _video.pause(); }
  @override
  Future<void> seek(Duration p) async { _el.currentTime = p.inMilliseconds / 1000; if (_pair) _video.currentTime = _el.currentTime; }
  @override
  Future<void> setVolume(double v) async {
    // Người xem vừa bật tiếng sau khi bị chặn tự phát: giờ dùng được thẻ tiếng.
    if (v > 0 && !_pair && _sound != null && _el == _video && _video.muted) {
      final on = !_video.paused, at = _video.currentTime, rate = _video.playbackRate;
      _pair = true;
      _el = _audio;
      _load(_audio, _sound!, at);
      _audio..defaultPlaybackRate = rate..playbackRate = rate..volume = v..muted = false;
      if (on) unawaited(play());
      return;
    }
    _el.volume = v;
    _el.muted = v == 0;
  }
  @override
  Future<void> setRate(double r) async { for (final x in [_el, if (_pair) _video]) { x.defaultPlaybackRate = r; x.playbackRate = r; } }

  void _clearTracks() { _tracks.clear(); while (_video.lastElementChild != null) { _video.lastElementChild!.remove(); } }
  @override
  Future<void> setSubtitle(String? url, String? label, String? lang) async {
    _clearTracks();
    if (url == null) return;
    if (_el != _video && !_pair) { _tracks.add(() => setSubtitle(url, label, lang)); return; }
    final t = web.HTMLTrackElement()..kind = 'subtitles'..label = label ?? ''..srclang = lang ?? ''..src = url;
    t.default_ = true;
    _video.append(t);
    t.track.mode = 'showing';
  }

  @override
  Future<void> togglePip() async {
    if (web.document.pictureInPictureElement != null) { await web.document.exitPictureInPicture().toDart; } else if (_pair || _el == _video) { await _video.requestPictureInPicture().toDart; }
  }
  @override
  Future<void> setFullscreen(bool on) async {
    try {
      if (on) { await web.document.documentElement!.requestFullscreen().toDart; } else if (web.document.fullscreenElement != null) { await web.document.exitFullscreen().toDart; }
    } catch (_) {}
  }
  @override
  Future<void> close() async {
    _info = _url = null;
    if (web.document.pictureInPictureElement != null) { try { await web.document.exitPictureInPicture().toDart; } catch (_) {} }
    _el.pause();
    _hls?.destroy();
    _hls = null;
    _clearTracks();
    for (final x in [_el, if (_pair) _video]) { x..pause()..removeAttribute('src')..load(); }
    _pair = false;
    _sound = null;
    web.window.navigator.mediaSession.playbackState = 'none';
  }
  @override
  Widget view(BoxFit fit) => HtmlElementView(key: ValueKey(fit), viewType: 'tuber-video', creationParams: fit == BoxFit.cover ? 'cover' : 'contain');
}
