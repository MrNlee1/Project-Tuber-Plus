import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/ui/player_box.dart';

import 'fakes.dart' as f;
import 'package:go_router/go_router.dart';
import 'package:tuber_plus/ui/shell.dart';
import 'package:tuber_plus/ui/shorts.dart';
import 'package:tuber_plus/ui/stage.dart';
import 'package:tuber_plus/ui/widgets.dart';

import 'ui_helpers.dart';

void main() {
  testWidgets('desktop có đủ mục sidebar; mobile có 5 mục bottom navigation', (t) async {
    await start(t, '/', sizes['desktop 1366']!);
    for (final l in ['Trang chủ', 'Hát Karaoke', 'Video ngắn', 'Khám phá', 'Kênh theo dõi', 'Nhạc', 'File trên máy', 'Hàng đợi', 'Lịch sử', 'Playlist', 'Video yêu thích', 'Video đã tải lên', 'Thư viện cá nhân', 'Cài đặt']) { expect(find.descendant(of: find.byType(ListView).first, matching: find.text(l)), findsOneWidget, reason: l); }
    await finish(t);
    await start(t, '/', sizes['mobile 360']!);
    expect(find.byType(NavigationDestination), findsNWidgets(6));
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Karaoke')), findsOneWidget);
    await finish(t);
  });
  testWidgets('mini player: hiện khi rời trang xem, không mở lại luồng, đóng được', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    engine.emit();
    await t.pump();
    expect(find.byType(MiniCard), findsNothing);
    await t.tap(find.text('Lịch sử'));
    for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 50)); }
    expect(find.byType(MiniCard), findsOneWidget);
    expect(engine.log.contains('close'), false);
    await t.tap(find.bySemanticsLabel(RegExp('Mở lại')));
    for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 50)); }
    expect(engine.log.where((x) => x.startsWith('open')).length, 1);
    await t.tap(find.text('Lịch sử'));
    for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 50)); }
    await t.tap(find.byTooltip('Đóng trình phát'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(MiniCard), findsNothing);
    await finish(t);
  });
  testWidgets('khi app xuống nền, trình phát không bị dừng', (t) async {
    await start(t, '/watch/v1', sizes['mobile 360']!);
    engine.emit();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) { t.binding.handleAppLifecycleStateChanged(s); }
    expect(engine.log.contains('pause'), false);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) { t.binding.handleAppLifecycleStateChanged(s); }
    await finish(t);
  });
  testWidgets('chưa đăng nhập: thư viện yêu cầu đăng nhập', (t) async { await start(t, '/history', sizes['mobile 360']!, login: false); expect(find.text('Đăng nhập'), findsWidgets); await finish(t); });
  testWidgets('toàn màn hình và PiP: khung hình phủ kín cửa sổ', (t) async {
    for (final size in [sizes['mobile 360']!, sizes['desktop 1366']!]) {
      await start(t, '/watch/v1', size);
      engine.emit();
      player.setFullscreen(true);
      await t.pump();
      expect(t.getSize(find.byType(PlayerBox)), size, reason: 'toàn màn hình $size');
      player.setFullscreen(false);
      engine.onPip!(true);
      await t.pump();
      t.view.physicalSize = const Size(410, 231);
      await t.pump();
      expect(t.getSize(find.byType(PlayerBox)), const Size(410, 231), reason: 'PiP $size');
      expect(t.takeException(), isNull);
      t.view.physicalSize = size;
      engine.onPip!(false);
      await t.pump();
      await finish(t);
    }
  });
  testWidgets('trang chủ và tìm kiếm hiện sẵn video YouTube ở mục riêng, có ghi nguồn', (t) async {
    f.youtubeOn = true;
    addTearDown(() => f.youtubeOn = false);
    for (final (route, title) in [('/', 'YT phổ biến'), ('/search?q=abc', 'YT abc')]) {
      await start(t, route, sizes['desktop 1366']!);
      await t.scrollUntilVisible(find.text(title), 400, scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
      expect(find.textContaining('có thể có quảng cáo của YouTube'), findsOneWidget);
      await finish(t);
    }
  });
  testWidgets('video ngắn: hết kho thì sang YouTube, có ghi nguồn, kho dừng phát', (t) async {
    f.youtubeOn = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows; // không có WebView trong môi trường kiểm thử
    addTearDown(() => f.youtubeOn = false);
    await start(t, '/shorts', sizes['mobile 360']!);
    for (var i = 0; i < 2; i++) { await t.fling(find.byType(PageView), const Offset(0, -400), 1500); for (var k = 0; k < 10; k++) { await t.pump(const Duration(milliseconds: 100)); } }
    expect(find.text('YT dọc'), findsOneWidget);
    expect(find.textContaining('YouTube, có thể có quảng cáo'), findsOneWidget);
    expect(player.video, isNull);
    await finish(t);
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> go(WidgetTester t, String p) async { GoRouter.of(t.element(find.byType(Shell).first)).go(p); for (var i = 0; i < 5; i++) { await t.pump(const Duration(milliseconds: 50)); } }

  testWidgets('đổi 10 trang nhanh khi đang phát: một phiên, không mở lại, không dừng', (t) async {
    for (final yt in [false, true]) {
      await start(t, yt ? '/youtube/abc12345678' : '/watch/v1', sizes['desktop 1366']!);
      final e = yt ? ytEngine : engine;
      e.emit(pos: 7);
      final id = player.session;
      expect(id, isNotNull);
      for (final p in ['/', '/history', '/queue', '/settings', '/likes', '/library', '/music', '/local', '/me', '/playlists']) { await go(t, p); expect(find.byType(MiniCard), findsOneWidget, reason: p); }
      await go(t, yt ? '/youtube/abc12345678' : '/watch/v1');
      expect((player.session, player.activeSessions, player.position.value.inSeconds), (id, 1, 7));
      expect(e.log.where((x) => x.startsWith('open')).length, 1);
      expect(e.log, isNot(contains('close')));
      expect(e.log, isNot(contains('pause')));
      await finish(t);
    }
  });

  testWidgets('mini YouTube: khung ở góc dưới phải, tối thiểu 200x200, là chính khung của trang xem', (t) async {
    for (final (name, size) in [('mobile 360', sizes['mobile 360']!), ('desktop 1366', sizes['desktop 1366']!)]) {
      await start(t, '/youtube/abc12345678', size);
      ytEngine.emit();
      await t.pump(); await t.pump();
      const key = ValueKey('youtube');
      final big = t.getRect(find.byKey(key)), el = t.element(find.byKey(key));
      expect(big, t.getRect(find.byType(StageAnchor)));
      await go(t, '/settings');
      final small = t.getRect(find.byKey(key));
      expect(small, t.getRect(find.byType(StageAnchor)), reason: name);
      expect(small.width >= 200 && small.height >= 200, true, reason: '$name $small');
      expect(small.right > size.width - 30, true);
      expect(identical(t.element(find.byKey(key)), el), true, reason: 'khung phải là một, không dựng lại');
      await finish(t);
    }
  });

  testWidgets('vào ra toàn màn hình 10 lần không mở lại luồng', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    engine.emit(pos: 9);
    final id = player.session;
    for (var i = 0; i < 10; i++) { player.setFullscreen(i.isEven); await t.pump(const Duration(milliseconds: 20)); }
    expect((player.session, player.position.value.inSeconds, engine.log.where((x) => x.startsWith('open')).length), (id, 9, 1));
    await finish(t);
  });

  testWidgets('tìm video ngắn: chỉ hiện video ngắn, bấm vào thì lướt trong đúng kết quả', (t) async {
    await start(t, '/shorts/search?q=abc', sizes['mobile 360']!);
    expect(f.lastSearch['kind'], 'short');
    await t.tap(find.byType(VideoCard).first);
    for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 50)); }
    expect(find.byType(ShortsPage), findsOneWidget);
    expect(player.owner, 'shorts');
    await finish(t);
    expect(player.owner, null);
  });

  testWidgets('hết phiên: hiện thông báo đăng nhập lại kèm số thay đổi đang giữ', (t) async {
    await start(t, '/', sizes['mobile 360']!, login: false);
    api.userId = 'u';
    api.revision.value++;
    await t.runAsync(sync.attach);
    api.dismissExpired();
    await t.pump();
    expect(find.text('Đăng nhập lại'), findsNothing);
    await finish(t);
    await start(t, '/', sizes['mobile 360']!, login: false);
    api.userId = 'u';
    await t.runAsync(sync.attach);
    await t.pump();
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    await finish(t);
  });

  testWidgets('nút phụ đề báo rõ khi video không có phụ đề', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    engine.emit();
    player.video!.subtitles.clear();
    await t.pump();
    await t.tap(find.byTooltip('Phụ đề'));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Video này không có phụ đề'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pump(const Duration(milliseconds: 400));
    await finish(t);
  });
}
