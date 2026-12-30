import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../brand.dart';
import 'engine.dart';

Future<Engine> createEngine() async {
  mk.MediaKit.ensureInitialized();
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.setTitle(Brand.name);
    await windowManager.setMinimumSize(const Size(360, 420));
  }
  final e = NativeEngine();
  e.controls = Platform.isWindows ? _WindowsControls(e) : await _ServiceControls.create(e);
  return e;
}

/// Điều khiển ở màn hình khóa, thông báo, tai nghe, phím media.
abstract class SystemControls {
  void update(MediaInfo? info, EngineState s, double rate);
}

class NativeEngine extends Engine {
  NativeEngine() {
    _v = VideoController(_p);
    final s = _p.stream;
    s.position.listen((_) => _emit());
    s.duration.listen((_) => _emit());
    s.playing.listen((_) => _emit());
    s.buffering.listen((_) => _emit());
    s.completed.listen((_) => _emit());
    s.error.listen((e) { debugPrint('mpv: $e'); if (_p.state.duration == Duration.zero) { _error = 'Không phát được video này'; _emit(); } });
    if (Platform.isAndroid) {
      _pipChannel.setMethodCallHandler((c) async { if (c.method == 'changed') onPip?.call(c.arguments as bool); });
    }
  }
  static const _pipChannel = MethodChannel('tuber/pip');
  final _p = mk.Player(configuration: const mk.PlayerConfiguration(title: Brand.name));
  /// Phải tạo trước lần open() đầu tiên: media_kit chỉ chờ bộ vẽ đã gắn sẵn. Tạo muộn thì hình đứng ở 0:00 trên Windows.
  late final VideoController _v;
  SystemControls? controls;
  MediaInfo? _info;
  String? _error;
  bool _winPip = false;
  Rect? _bounds;

  void _emit() {
    if (_info == null) return;
    final x = _p.state;
    final st = EngineState(position: x.position, duration: x.duration, playing: x.playing, buffering: x.buffering, ended: x.completed, error: _error, session: _info!.session);
    onState?.call(st);
    controls?.update(_info, st, x.rate);
  }

  @override
  bool get adaptive => false;
  @override
  bool get supportsPip => Platform.isAndroid || Platform.isWindows;

  @override
  bool get loaded => _info != null;
  @override
  Future<void> open(String url, MediaInfo info, {Duration start = Duration.zero, bool loop = false}) async {
    _info = info;
    _error = null;
    await _p.setPlaylistMode(loop ? mk.PlaylistMode.single : mk.PlaylistMode.none);
    await _p.open(mk.Media(url, start: start > Duration.zero ? start : null));
  }

  @override
  Future<void> play() => _p.play();
  @override
  Future<void> pause() => _p.pause();
  @override
  Future<void> seek(Duration p) => _p.seek(p);
  @override
  Future<void> setVolume(double v) => _p.setVolume(v * 100);
  @override
  Future<void> setRate(double r) => _p.setRate(r);
  @override
  Future<void> setSubtitle(String? url, String? label, String? lang) => _p.setSubtitleTrack(url == null ? mk.SubtitleTrack.no() : url.startsWith('data:') ? mk.SubtitleTrack.data(UriData.parse(url).contentAsString(), title: label, language: lang) : mk.SubtitleTrack.uri(url, title: label, language: lang));

  @override
  Future<void> togglePip() async {
    if (Platform.isAndroid) { await _pipChannel.invokeMethod('enter', {'w': _p.state.width ?? 16, 'h': _p.state.height ?? 9}); return; }
    if (!Platform.isWindows) return;
    // Đổi giao diện trước khi thu nhỏ, và chỉ đổi lại sau khi cửa sổ đã lớn như cũ.
    if (!_winPip) {
      _winPip = true;
      onPip?.call(true);
      _bounds = await windowManager.getBounds();
      final w = _p.state.width ?? 16, h = _p.state.height ?? 9;
      await windowManager.setMinimumSize(const Size(200, 120));
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
      await windowManager.setSize(w >= h ? Size(426, 426 * h / w) : Size(240, 240 * h / w));
      await windowManager.setAlignment(Alignment.bottomRight);
      await windowManager.setAlwaysOnTop(true);
    } else {
      await windowManager.setAlwaysOnTop(false);
      await windowManager.setTitleBarStyle(TitleBarStyle.normal);
      await windowManager.setMinimumSize(const Size(360, 420));
      if (_bounds != null) await windowManager.setBounds(_bounds);
      _winPip = false;
      onPip?.call(false);
    }
  }

  @override
  Future<void> setFullscreen(bool on) async {
    if (Platform.isWindows || Platform.isMacOS) { if (Platform.isWindows) await windowManager.setFullScreen(on); return; }
    await SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    final wide = (_p.state.width ?? 16) >= (_p.state.height ?? 9);
    await SystemChrome.setPreferredOrientations(on && wide ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : []);
  }

  @override
  Future<void> close() async {
    _info = null;
    controls?.update(null, const EngineState(), 1);
    if (_winPip) await togglePip();
    await _p.stop();
  }

  @override
  Widget view(BoxFit fit) => Video(controller: _v, controls: NoVideoControls, fit: fit, pauseUponEnteringBackgroundMode: false, resumeUponEnteringForegroundMode: false);
}

/// Android: foreground service + MediaSession. iOS/macOS: Now Playing + Remote Command Center.
class _ServiceControls extends BaseAudioHandler with SeekHandler implements SystemControls {
  _ServiceControls(this.e);
  final NativeEngine e;
  String? _id;
  bool _wasPlaying = false, _resumeAfterInterruption = false;
  DateTime _last = DateTime(0);

  static Future<_ServiceControls> create(NativeEngine e) async {
    final h = await AudioService.init(
      builder: () => _ServiceControls(e),
      config: const AudioServiceConfig(androidNotificationChannelId: 'app.tuberplus.playback', androidNotificationChannelName: 'Đang phát', androidNotificationOngoing: true, androidStopForegroundOnPause: true),
    );
    final s = await AudioSession.instance;
    await s.configure(const AudioSessionConfiguration.music());
    s.becomingNoisyEventStream.listen((_) => e.pause()); // rút tai nghe
    s.interruptionEventStream.listen((i) {
      if (i.begin) { h._resumeAfterInterruption = h._wasPlaying && i.type == AudioInterruptionType.pause; if (i.type != AudioInterruptionType.duck) e.pause(); }
      else if (h._resumeAfterInterruption) { h._resumeAfterInterruption = false; e.play(); }
    });
    return h;
  }

  @override
  void update(MediaInfo? info, EngineState s, double rate) {
    if (info == null) {
      _id = null; _wasPlaying = false;
      mediaItem.add(null);
      playbackState.add(PlaybackState());
      AudioSession.instance.then((x) => x.setActive(false));
      return;
    }
    final now = DateTime.now();
    if (_id == info.id && s.playing == _wasPlaying && now.difference(_last).inMilliseconds < 1000) return;
    _last = now;
    if (s.playing && !_wasPlaying) AudioSession.instance.then((x) => x.setActive(true));
    _wasPlaying = s.playing;
    if (_id != info.id) {
      _id = info.id;
      mediaItem.add(MediaItem(id: info.id, title: info.title, artist: info.artist, duration: info.duration, artUri: info.art == null ? null : Uri.parse(info.art!)));
    }
    playbackState.add(PlaybackState(
      controls: [MediaControl.skipToPrevious, s.playing ? MediaControl.pause : MediaControl.play, MediaControl.skipToNext, MediaControl.stop],
      androidCompactActionIndices: const [0, 1, 2],
      systemActions: const {MediaAction.seek, MediaAction.playPause},
      processingState: s.ended ? AudioProcessingState.completed : s.buffering ? AudioProcessingState.buffering : AudioProcessingState.ready,
      playing: s.playing, updatePosition: s.position, speed: rate,
    ));
  }

  @override
  Future<void> play() => e.play();
  @override
  Future<void> pause() => e.pause();
  @override
  Future<void> seek(Duration position) => e.seek(position);
  @override
  Future<void> rewind() => e.seek(e._p.state.position - const Duration(seconds: 10));
  @override
  Future<void> fastForward() => e.seek(e._p.state.position + const Duration(seconds: 10));
  @override
  Future<void> skipToNext() async => e.onSkip?.call(1);
  @override
  Future<void> skipToPrevious() async => e.onSkip?.call(-1);
  @override
  Future<void> stop() async { await e.pause(); await super.stop(); }
}

/// Windows System Media Transport Controls, cài đặt ở windows/runner/smtc.cpp.
class _WindowsControls implements SystemControls {
  _WindowsControls(NativeEngine e) {
    _ch.setMethodCallHandler((c) async {
      switch (c.method) {
        case 'play': await e.play();
        case 'pause': await e.pause();
        case 'seekBy': await e.seek(e._p.state.position + Duration(seconds: c.arguments as int));
      }
    });
  }
  static const _ch = MethodChannel('tuber/smtc');
  String? _key;
  @override
  void update(MediaInfo? i, EngineState s, double rate) {
    final key = '${i?.id}|${s.playing}|${s.duration.inSeconds}|${s.position.inSeconds ~/ 5}';
    if (key == _key) return;
    _key = key;
    _ch.invokeMethod('update', i == null ? {'active': false} : {'active': true, 'title': i.title, 'artist': i.artist, 'playing': s.playing, 'positionMs': s.position.inMilliseconds, 'durationMs': s.duration.inMilliseconds})
        .catchError((Object e) { debugPrint('smtc: $e'); });
  }
}
