import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/ui/player_box.dart';
import 'package:tuber_plus/up_next.dart';

import 'ui_helpers.dart';

Future<void> settle(WidgetTester t) async { for (var i = 0; i < 12; i++) { await t.pump(const Duration(milliseconds: 60)); } }
Future<void> end(WidgetTester t) async { engine.emit(pos: 59); engine.emit(pos: 60, playing: false, ended: true); await settle(t); }

void main() {
  testWidgets('video dài: hết thì sang video chưa xem, trang đổi theo, không quay vòng sớm', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    final seen = [player.video!.id];
    for (var i = 0; i < 4; i++) { await end(t); seen.add(player.video!.id); expect(find.textContaining('Phát video này'), findsNothing); }
    expect(seen.toSet().length, 5, reason: '$seen');
    await finish(t);
  });
  testWidgets('mini player cũng chuyển tiếp mà không đổi trang', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    await t.tap(find.text('Lịch sử'));
    await settle(t);
    await end(t);
    expect(player.video!.id, isNot('v1'));
    expect(find.byTooltip('Đóng trình phát'), findsOneWidget);
    await finish(t);
  });
  testWidgets('tắt công tắc hoặc đang gõ thì đứng yên', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    await t.showKeyboard(find.byType(TextField).first);
    await t.pump();
    await end(t);
    expect(player.video!.id, 'v1');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    await t.runAsync(() => setAutoNext(false));
    await end(t);
    expect(player.video!.id, 'v1');
    autoNext.value = true;
    await loadAutoNext();
    expect(autoNext.value, false, reason: 'phải nhớ lựa chọn');
    await finish(t);
  });
  testWidgets('video ngắn trong kho: hết thì sang video sau', (t) async {
    await start(t, '/shorts', sizes['mobile 360']!);
    final a = player.video!.id;
    await end(t);
    expect(player.video!.id, isNot(a));
    await finish(t);
  });
  testWidgets('chỉ chuyển sang video liên quan, dù máy chủ xếp video lạ lên đầu', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    for (var i = 0; i < 6; i++) { await end(t); expect(player.video!.id, isIn(['v3', 'v4', 'v5', 'v6'])); }
    await finish(t);
  });
  testWidgets('YouTube: danh sách tiếp theo bỏ video đã xem', (t) async {
    await start(t, '/settings', sizes['desktop 1366']!);
    late List<Video> a, b;
    await t.runAsync(() async { a = await ytRelated.after('dau'); b = await ytRelated.after('lq1'); });
    expect([for (final v in a) v.id], ['lq1', 'lq2']);
    expect([for (final v in b) v.id], ['lq2']);
    await finish(t);
  });
  testWidgets('nút Bài sau, Bài trước đi theo danh sách kết hợp và quay lại được', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    await t.tap(find.byTooltip('Bài sau')); await settle(t);
    final b = player.video!.id;
    expect(b, isNot('v1'));
    await t.tap(find.byTooltip('Bài sau')); await settle(t);
    final c = player.video!.id;
    expect({c, b, 'v1'}.length, 3);
    await t.tap(find.byTooltip('Bài trước')); await settle(t);
    expect(player.video!.id, b);
    await t.tap(find.byTooltip('Bài trước')); await settle(t);
    expect(player.video!.id, 'v1');
    await t.tap(find.byTooltip('Bài sau')); await settle(t);
    expect(player.video!.id, b, reason: 'đi tới lại đúng bài vừa rời');
    await finish(t);
  });
  testWidgets('chế độ rạp: khung rộng ra, không mở phiên mới; thu nhỏ video thì về trang trước và còn khung nhỏ', (t) async {
    await start(t, '/watch/v1', sizes['desktop 1366']!);
    engine.emit(pos: 9); await t.pump();
    final id = player.session, before = t.getSize(find.byType(PlayerBox)).width;
    await t.tap(find.byTooltip('Chế độ rạp chiếu phim')); await settle(t);
    expect(t.getSize(find.byType(PlayerBox)).width, greaterThan(before));
    expect(player.session, id);
    await t.tap(find.byTooltip('Thoát chế độ rạp')); await settle(t);
    expect(t.getSize(find.byType(PlayerBox)).width, before);
    await t.tap(find.byTooltip('Thu nhỏ video')); await settle(t);
    expect((player.session, player.state.playing), (id, true));
    expect(find.byTooltip('Đóng trình phát'), findsOneWidget);
    await finish(t);
  });
  test('nhận ra video ngắn', () {
    Video v(String title, num d, [String kind = 'video']) => Video.of({'id': 'x', 'title': title, 'source': 'youtube', 'kind': kind, 'durationS': d});
    expect([isShort(v('Bài hát', 200)), isShort(v('Cười #shorts', 40)), isShort(v('Cười #short', 600)), isShort(v('Dọc', 30, 'short')), isShort(v('Nhạc ngắn', 90))], [false, true, false, true, false]);
  });
}
