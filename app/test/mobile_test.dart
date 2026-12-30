import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/ui/install_app.dart';
import 'package:tuber_plus/ui/player_box.dart';
import 'package:tuber_plus/ui/voice_button.dart';

import 'ui_helpers.dart';

void main() {
  final phone = sizes['mobile 360']!;
  Future<void> settle(WidgetTester t) async { for (var i = 0; i < 12; i++) { await t.pump(const Duration(milliseconds: 50)); } }

  testWidgets('điện thoại: Karaoke ở thanh dưới, không còn ở thanh trên', (t) async {
    await start(t, '/', phone, login: false);
    expect(find.byTooltip('Hát Karaoke'), findsNothing);
    await t.tap(find.text('Karaoke'));
    await settle(t);
    expect(find.text('Tìm bài hát hoặc dán liên kết YouTube'), findsWidgets);
    expect(t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    expect(t.takeException(), isNull);
    await finish(t);
  });

  testWidgets('vuốt xuống trên video: rời trang, video phát tiếp ở khung nhỏ; vuốt ngắn thì ở lại', (t) async {
    await start(t, '/watch/v1', phone, login: false);
    engine.emit(pos: 9);
    await settle(t);
    final id = player.session, at = t.getCenter(find.byType(PlayerBox));
    await t.dragFrom(at, const Offset(0, 60));
    await settle(t);
    expect(find.byTooltip('Đóng trình phát'), findsNothing);
    await t.dragFrom(at, const Offset(0, 260));
    await settle(t);
    expect((player.session, player.state.playing), (id, true));
    expect(find.byTooltip('Đóng trình phát'), findsOneWidget);
    await finish(t);
  });

  for (final from in ['/watch/v1', '/youtube/abcdefghijk']) {
    testWidgets('sang Video ngắn từ $from: video cũ không còn phát, không phải bấm', (t) async {
      await start(t, from, phone, login: false);
      (from.startsWith('/y') ? ytEngine : engine).emit(pos: 9);
      await settle(t);
      final old = player.video!.id;
      GoRouter.of(t.element(find.byType(AppBar))).go('/shorts');
      await settle(t);
      expect(player.owner, 'shorts');
      expect(player.video?.id != old || !player.state.playing, isTrue);
      expect(find.byTooltip('Phát video ngắn này'), findsNothing);
      expect(find.byTooltip('Đóng trình phát'), findsNothing);
      await finish(t);
    });
  }

  test('lỗi giọng nói và hướng dẫn cài có đủ câu', () {
    for (final c in ['not-allowed', 'network', 'audio-capture', 'unsupported', '']) { expect(voiceError(c), isNotEmpty); }
    for (final k in ['app', 'ios', 'android', 'desktop']) { expect(installSteps(k).length, greaterThan(1)); }
  });
}
