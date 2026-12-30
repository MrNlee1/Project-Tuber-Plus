import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/ktv.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/player/engine.dart';
import 'package:tuber_plus/ui/player_box.dart';

import 'fakes.dart' as f;
import 'ui_helpers.dart';

Future<void> settle(WidgetTester t) async { for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 50)); } }

void main() {
  test('đọc liên kết YouTube, từ chối trang khác', () {
    for (final u in ['https://www.youtube.com/watch?v=abc12345678&t=5', 'https://youtu.be/abc12345678?si=x', 'https://m.youtube.com/shorts/abc12345678', 'https://music.youtube.com/watch?v=abc12345678']) { expect(youtubeId(u), 'abc12345678', reason: u); }
    for (final u in ['em gái mưa', 'https://evil.com/watch?v=abc12345678', 'https://youtube.com.evil.com/watch?v=abc12345678', 'https://youtu.be/ngan', 'javascript:alert(1)']) { expect(youtubeId(u), null, reason: u); }
  });
  test('chỉ thêm chữ karaoke khi còn thiếu', () { expect(karaokeQuery('diễm xưa'), 'diễm xưa karaoke'); expect(karaokeQuery('Karaoke diễm xưa'), 'Karaoke diễm xưa'); });
  testWidgets('hết bài thì tự sang bài sau; hàng chờ hết thì dừng', (t) async {
    await start(t, '/ktv', sizes['desktop 1366']!, login: false);
    ktv.add(Video.of(f.video(1))); ktv.add(Video.of(f.video(2))); ktv.add(Video.of(f.video(3)));
    await settle(t);
    expect([ktv.current!.id, ktv.queue.length], ['v1', 2]);
    expect(engine.log.contains('sub vi'), true, reason: 'tự bật lời');
    ktv.prioritize(1);
    void end() { engine.emit(); engine.onState!(const EngineState(ended: true, duration: Duration(seconds: 60))); }
    end(); await settle(t);
    expect([ktv.current!.id, ktv.queue.length], ['v3', 1]);
    end(); await settle(t); end(); await settle(t);
    expect([ktv.current, player.video], [null, null]);
    await finish(t);
  });
  testWidgets('mở rộng sân khấu ẩn khung ứng dụng và không mở lại luồng', (t) async {
    await start(t, '/ktv', sizes['desktop 1366']!, login: false);
    ktv.add(Video.of(f.video(1))); await settle(t); engine.emit(); await t.pump();
    final before = t.state(find.byType(PlayerBox));
    await t.tap(find.byTooltip('Mở rộng sân khấu')); await settle(t);
    expect(find.byType(AppBar), findsNothing); expect(find.text('Chọn bài'), findsNothing);
    expect(identical(before, t.state(find.byType(PlayerBox))), true);
    expect(engine.log.where((x) => x.startsWith('open')).length, 1);
    await t.tap(find.byTooltip('Thu nhỏ sân khấu')); await settle(t);
    expect(find.byType(AppBar), findsOneWidget);
    await finish(t);
  });
  testWidgets('hàng chờ còn nguyên sau khi mở lại trang', (t) async {
    await start(t, '/ktv', sizes['mobile 360']!, login: false);
    ktv.add(Video.of(f.video(1))); ktv.add(Video.of(f.video(2))); await settle(t);
    ktv = Ktv(); await t.runAsync(ktv.restore);
    expect(ktv.queue.map((v) => v.id), ['v2']);
    await finish(t);
  });
  testWidgets('khi chưa có khóa API: hướng dẫn dán liên kết, không quay mãi', (t) async {
    await start(t, '/ktv', sizes['desktop 1366']!, login: false);
    await t.enterText(find.widgetWithText(TextField, 'Tìm bài hát hoặc dán liên kết YouTube'), 'diễm xưa');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle(t);
    await t.scrollUntilVisible(find.text('Tìm trên YouTube'), 300, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await finish(t);
  });
  testWidgets('khi có khóa API: kết quả YouTube nằm riêng và ghi rõ có thể có quảng cáo', (t) async {
    f.youtubeOn = true;
    addTearDown(() => f.youtubeOn = false);
    await start(t, '/ktv', sizes['desktop 1366']!, login: false);
    await t.enterText(find.widgetWithText(TextField, 'Tìm bài hát hoặc dán liên kết YouTube'), 'diễm xưa');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await settle(t);
    await t.scrollUntilVisible(find.text('YT diễm xưa karaoke'), 300, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    expect(find.text('Phát bằng trình phát chính thức, có thể có quảng cáo của YouTube'), findsOneWidget);
    await finish(t);
  });
  testWidgets('đang xem video mà sang Karaoke hay Video ngắn: không ngắt, có khung nhỏ; chọn bài mới đổi', (t) async {
    for (final to in ['/ktv', '/shorts']) {
      await start(t, '/watch/v1', sizes['desktop 1366']!, login: false);
      engine.emit(pos: 9);
      final id = player.session;
      GoRouter.of(t.element(find.byType(AppBar))).go(to);
      await settle(t);
      expect((player.session, player.state.playing, player.owner), (id, true, null), reason: to);
      expect(find.byTooltip('Đóng trình phát'), findsOneWidget, reason: to);
      if (to == '/ktv') { ktv.add(Video.of(f.video(2))); await settle(t); expect((player.video!.id, player.owner), ('v2', 'ktv')); expect(find.byTooltip('Đóng trình phát'), findsNothing); }
      await finish(t);
    }
  });
}
