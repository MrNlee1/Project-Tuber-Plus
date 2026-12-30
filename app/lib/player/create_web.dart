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
    _el..playsInline = true..crossOrigin = 'anonymous'..preload = 'auto';
    _el.style..width = '100%'..height = '100%'..backgroundColor = 'black'..setProperty('pointer-events', 'none');
    ui_web.platformViewRegistry.registerViewFactory('tuber-video', (int _, {Object? params}) {
      final box = web.HTMLDivElement();
      box.style..width = '100%'..height = '100%';
      _el.style.objectFit = '$params';
      // Dời thẻ video sang khung mới làm trình duyệt tạm dừng; phát tiếp nếu trước đó đang phát.
      final was = !_el.paused;
      _moving = true;
      box.append(_el);
      Timer(const Duration(milliseconds: 80), () { if (was && _el.paused) play(); });
      Timer(const Duration(milliseconds: 300), () { _moving = false; _emit(); });
      return box;
    });
    for (final e in ['timeupdate', 'durationchange', 'play', 'playing', 'pause', 'waiting', 'seeked', 'ended', 'canplay']) {
      _el.addEventListener(e, ((web.Event _) { if (!_moving) _emit(); }).toJS);
    }
    _el.addEventListener('error', ((web.Event _) { if (_info != null) { _error = _el.src.startsWith('blob:') && _hls == null ? 'Không đọc được file. File có thể đã bị xóa, đổi chỗ, hoặc trình duyệt không hỗ trợ định dạng này.' : 'Không phát được video này'; _emit(); } }).toJS);
    final ms = web.window.navigator.mediaSession;
    void act(String a, void Function() f) { try { ms.setActionHandler(a, ((JSAny? _) => f()).toJS); } catch (_) {} }
    act('play', play);
    // Trình duyệt hỗ trợ sẽ tự gọi khi người dùng sang tab khác trong lúc video đang phát.
    act('enterpictureinpicture', () { if (_info != null && _el.videoWidth > 0) _el.requestPictureInPicture().toDart.ignore(); });
    _el.addEventListener('enterpictureinpicture', ((web.Event _) => onFloat?.call()).toJS);
    // Bấm X ở cửa sổ nổi thì trình duyệt dừng video ngay lúc đó; phát tiếp trong trang. Người xem đã tự dừng từ trước thì để yên.
    _el.addEventListener('pause', ((web.Event _) { _pausedAt = DateTime.now(); }).toJS);
    _el.addEventListener('leavepictureinpicture', ((web.Event _) {
      final at = DateTime.now(), was = !_el.paused;
      Timer(const Duration(milliseconds: 150), () { if (_info != null && _el.paused && !_el.ended && (was || at.difference(_pausedAt).inMilliseconds < 500)) play(); });
      onFloat?.call();
    }).toJS);
    act('pause', pause);
    act('seekbackward', () => _el.currentTime -= 10);
    act('seekforward', () => _el.currentTime += 10);
    act('previoustrack', () => onSkip?.call(-1));
    act('nexttrack', () => onSkip?.call(1));
  }
  final _el = web.HTMLVideoElement();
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
    _hls?.destroy();
    _hls = null;
    _info = info;
    _error = null;
    _clearTracks();
    _el.loop = loop;
    final s = start.inMilliseconds / 1000;
    if (url.startsWith('blob:')) {
      _el.src = url;
      if (s > 0) _el.addEventListener('loadedmetadata', ((web.Event _) { _el.currentTime = s; }).toJS, web.AddEventListenerOptions(once: true));
    } else if (_Hls.isSupported()) {
      final h = _hls = _Hls(_HlsConfig(startPosition: s > 0 ? s : -1, capLevelToPlayerSize: true));
      h.on('hlsError', ((JSAny? _, _HlsError d) { if (d.fatal) { _error = 'Mất kết nối tới video. Hãy thử lại.'; _emit(); } }).toJS);
      h.loadSource(url);
      h.attachMedia(_el);
    } else {
      _el.src = url;
      if (s > 0) _el.addEventListener('loadedmetadata', ((web.Event _) { _el.currentTime = s; }).toJS, web.AddEventListenerOptions(once: true));
    }
    web.window.navigator.mediaSession.metadata = web.MediaMetadata(web.MediaMetadataInit(title: info.title, artist: info.artist, artwork: [if (info.art != null) web.MediaImage(src: info.art!)].toJS));
    unawaited(play()); // không chờ: video khác có thể thay vào trước khi tải xong
  }

  @override
  bool get loaded => _info != null;
  @override
  Future<void> play() async {
    try { await _el.play().toDart; } catch (e) { if ('$e'.contains('NotAllowed') && !_el.muted) onAutoplayBlocked?.call(); }
  }
  @override
  Future<void> pause() async => _el.pause();
  @override
  Future<void> seek(Duration p) async => _el.currentTime = p.inMilliseconds / 1000;
  @override
  Future<void> setVolume(double v) async { _el.volume = v; _el.muted = v == 0; }
  @override
  Future<void> setRate(double r) async { _el.defaultPlaybackRate = r; _el.playbackRate = r; }

  void _clearTracks() { while (_el.lastElementChild != null) { _el.lastElementChild!.remove(); } }
  @override
  Future<void> setSubtitle(String? url, String? label, String? lang) async {
    _clearTracks();
    if (url == null) return;
    final t = web.HTMLTrackElement()..kind = 'subtitles'..label = label ?? ''..srclang = lang ?? ''..src = url;
    t.default_ = true;
    _el.append(t);
    t.track.mode = 'showing';
  }

  @override
  Future<void> togglePip() async {
    if (web.document.pictureInPictureElement != null) { await web.document.exitPictureInPicture().toDart; } else { await _el.requestPictureInPicture().toDart; }
  }
  @override
  Future<void> setFullscreen(bool on) async {
    try {
      if (on) { await web.document.documentElement!.requestFullscreen().toDart; } else if (web.document.fullscreenElement != null) { await web.document.exitFullscreen().toDart; }
    } catch (_) {}
  }
  @override
  Future<void> close() async {
    _info = null;
    if (web.document.pictureInPictureElement != null) { try { await web.document.exitPictureInPicture().toDart; } catch (_) {} }
    _el.pause();
    _hls?.destroy();
    _hls = null;
    _clearTracks();
    _el.removeAttribute('src');
    _el.load();
    web.window.navigator.mediaSession.playbackState = 'none';
  }
  @override
  Widget view(BoxFit fit) => HtmlElementView(key: ValueKey(fit), viewType: 'tuber-video', creationParams: fit == BoxFit.cover ? 'cover' : 'contain');
}
