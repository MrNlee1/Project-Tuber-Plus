import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'api.dart';
import 'app_state.dart';
import 'brand.dart';
import 'models.dart';
import 'player/create.dart';
import 'player/player.dart';
import 'player/youtube_engine.dart';
import 'up_next.dart';
import 'ui/play_panel.dart';
import 'ui/account.dart';
import 'ui/dom.dart';
import 'ui/install_app.dart';
import 'ui/ktv.dart';
import 'ui/free_music.dart';
import 'ui/local.dart';
import 'ui/now.dart';
import 'ui/search.dart';
import 'ui/pages.dart';
import 'ui/shell.dart';
import 'ui/shorts.dart';
import 'ui/watch.dart';
import 'ui/youtube.dart';

/// Đếm hộp thoại và menu đang mở để khung YouTube không nhận chuột bên dưới chúng.
class _Shield extends NavigatorObserver {
  static final _open = <Route<dynamic>>{};
  void _set(Route<dynamic>? r, bool on) { if (r is! PopupRoute) return; on ? _open.add(r) : _open.remove(r); shieldFrames(_open.isNotEmpty); }
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route, true);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route, false);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route, false);
}

GoRouter buildRouter([String initial = '/']) {
  GoRoute r(String p, Widget Function(GoRouterState) b) => GoRoute(path: p, pageBuilder: (_, s) => NoTransitionPage(key: ValueKey('${s.uri}#${s.pageKey.value}'), child: b(s)));
  return GoRouter(initialLocation: initial, observers: [_Shield()], routes: [
    ShellRoute(observers: [_Shield()], builder: (_, s, child) => Shell(location: s.uri.path, child: child), routes: [
      r('/', (s) => HomePage(key: ValueKey(s.uri), category: s.uri.queryParameters['category'])),
      r('/ktv', (_) => const KtvPage()),
      r('/shorts', (s) => ShortsPage(first: s.uri.queryParameters['v'], seed: switch (s.extra) { final List<Video> l => l, final Video v when v.youtube => [v], _ => const [] })),
      r('/shorts/search', (s) => SearchPage(s.uri.queryParameters['q'] ?? '', kind: 'short')),
      r('/now', (_) => const NowPage()),
      r('/queue', (_) => const QueuePage()),
      r('/music', (_) => const MusicPage()),
      r('/free-music', (s) => FreeMusicPage(q: s.uri.queryParameters['q'] ?? '')),
      r('/free-music/:id', (s) => FreeAlbumPage(s.pathParameters['id']!)),
      r('/local', (_) => const LocalPage()),
      r('/me', (_) => const ProfilePage()),
      r('/devices', (_) => const DevicesPage()),
      r('/storage', (_) => const StoragePage()),
      r('/explore', (s) => ExplorePage(q: s.uri.queryParameters['q'] ?? '')),
      r('/subscriptions', (_) => const SubscriptionsPage()),
      r('/history', (_) => const HistoryPage()),
      r('/playlists', (_) => const PlaylistsPage()),
      r('/playlist/:id', (s) => PlaylistPage(s.pathParameters['id']!)),
      r('/likes', (_) => const LikesPage()),
      r('/uploads', (_) => const UploadsPage()),
      r('/library', (_) => const LibraryPage()),
      r('/settings', (_) => const SettingsPage()),
      r('/search', (s) => SearchPage(s.uri.queryParameters['q'] ?? '', kind: s.uri.queryParameters['k'] == 'music' ? 'music' : 'video')),
      r('/notifications', (_) => const NotificationsPage()),
      r('/upload', (_) => const UploadPage()),
      r('/login', (_) => const LoginPage()),
      r('/channel/:id', (s) => ChannelPage(s.pathParameters['id']!)),
      r('/watch/:id', (s) => WatchPage(s.pathParameters['id']!)),
      // Khóa không gồm mã video: khi tự chuyển tiếp, trang giữ nguyên trình phát nên không thoát toàn màn hình.
      GoRoute(path: '/youtube/:id', pageBuilder: (_, s) => NoTransitionPage(key: ValueKey('yt#${s.pageKey.value}'), child: YouTubePage(s.pathParameters['id']!, v: s.extra is Video ? s.extra as Video : null))),
    ]),
  ]);
}

class TuberApp extends StatefulWidget {
  const TuberApp({super.key, this.initial = '/'});
  final String initial;
  @override
  State<TuberApp> createState() => _TuberAppState();
}

class _TuberAppState extends State<TuberApp> {
  late final router = buildRouter(widget.initial);
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: themeMode, builder: (_, m, _) => MaterialApp.router(
        title: Brand.name, debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.light), darkTheme: buildTheme(Brightness.dark), themeMode: m, routerConfig: router));
}

/// Trên desktop nhận đường dẫn mở đầu, ví dụ: `tuber_plus.exe /watch/ID`
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  GoRouter.optionURLReflectsImperativeAPIs = true; // URL trên web luôn đúng với trang đang xem
  api = Api();
  await api.loadCode();
  player = Player(await createEngine(), api, yt: canEmbed ? YouTubeEngine() : null);
  wire();
  player.subLang = await api.store.read('subLang');
  // Nạp dữ liệu trên máy trước khi hỏi máy chủ, để mất mạng vẫn dùng được.
  await Future.wait([loadTheme(), loadAutoNext(), loadTheater(), loadSearches(), loadInstall(), local.restore(), freeMusic.load(), queue.restore()]);
  await Future.any([api.restore(), Future<void>.delayed(const Duration(seconds: 3))]);
  runApp(TuberApp(initial: args.where((a) => a.startsWith('/')).firstOrNull ?? '/'));
}
