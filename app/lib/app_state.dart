import 'package:flutter/material.dart';

import 'api.dart';
import 'free_music.dart';
import 'ktv.dart';
import 'local_media.dart';
import 'models.dart';
import 'player/player.dart';
import 'queue.dart';
import 'sync.dart';
import 'up_next.dart';

export 'queue.dart' show Repeat;

late Api api;
late Player player;
Ktv ktv = Ktv();
PlayQueue queue = PlayQueue();
SyncQueue sync = SyncQueue();
UpNext upNext = UpNext();
YouTubeRelated ytRelated = YouTubeRelated();
LocalMedia local = LocalMedia();
FreeMusic freeMusic = FreeMusic();
final themeMode = ValueNotifier(ThemeMode.dark);

/// Thông báo ngắn từ phần không có giao diện (hàng đợi, đồng bộ). Khung ứng dụng hiển thị.
void Function(String)? onNotice;
void notice(String m) => onNotice?.call(m);

Future<void> setTheme(ThemeMode m) async { themeMode.value = m; Lib.setting('theme', m.name); await api.store.write('theme', m.name); }
Future<void> loadTheme() async { themeMode.value = ThemeMode.values.asNameMap()[await api.store.read('theme')] ?? ThemeMode.dark; }

/// Nối bộ phát với hàng đợi, đồng bộ và cài đặt. Gọi một lần sau khi tạo [api] và [player].
void wire() {
  if (api.store case final SecureKeyStore k) k.onFull = notice;
  player
    ..onNotice = notice
    ..onTick = (() => queue.mark())
    ..onSkip = ((d) => player.owner == 'ktv' ? (d > 0 ? ktv.next() : ktv.replay()) : upNext.step(d))
    ..onProgress = ((v, pos) { if (v.source == 'local') { local.progress(v.id, pos); } else if (v.syncs) { Lib.progress(v, pos); }})
    ..onSubLang = ((l) { api.store.write('subLang', l).ignore(); Lib.setting('subLang', l); });
  api.addListener(_account);
}

Json? _applied;
void _account() {
  sync.attach();
  final me = api.me;
  if (me == null || identical(me, _applied)) return;
  _applied = me;
  final s = me['settings'] as Json? ?? const {};
  bool has(String k) => s.containsKey(k) && !sync.ops.any((o) => o.merge == 'setting|$k'); // thay đổi chưa gửi trên máy này được ưu tiên
  if (has('theme')) { themeMode.value = ThemeMode.values.asNameMap()[s['theme']] ?? themeMode.value; api.store.write('theme', themeMode.value.name).ignore(); }
  if (has('autoNext')) { autoNext.value = s['autoNext'] == true; api.store.write('autoNext', autoNext.value ? 'on' : 'off').ignore(); }
  if (has('subLang')) player.subLang = s['subLang'];
}

/// Lấy đủ thông tin để phát, theo nguồn. Báo ApiError nếu nội dung không còn hoặc không được phép.
Future<VideoDetail> resolveVideo(Video v) async {
  switch (v.source) {
    case 'local': return local.resolve(v.id);
    case 'free':
      if (!(v.url ?? '').startsWith('https://archive.org/download/')) throw ApiError(404, 'địa chỉ nhạc không hợp lệ');
      return VideoDetail.of({...v.json, 'playback': {'hlsUrl': v.url}});
    case 'youtube':
      final d = VideoDetail.of({...v.json, 'positionS': v.positionS});
      if (api.signedIn) {
        try { final s = await api.get('/me/youtube/${v.id}').timeout(const Duration(milliseconds: 1500)); d..liked = s['liked']..positionS = (s['positionS'] as num).toDouble(); } catch (_) {/* vẫn phát, chỉ không xem tiếp từ chỗ cũ */}
      }
      return d;
  }
  return VideoDetail.of(await api.get('/videos/${v.id}'));
}

/// Trang xem của một video.
String pageOf(Video v) => switch (v.source) { 'youtube' => '/youtube/${v.id}', 'local' || 'free' => '/now', _ => '/watch/${v.id}' };
