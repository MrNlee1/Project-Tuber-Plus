import 'package:flutter_test/flutter_test.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/free_music.dart';
import 'package:tuber_plus/models.dart';

import 'ui_helpers.dart';

void main() {
  Future<void> settle(WidgetTester t) async { for (var i = 0; i < 12; i++) { await t.pump(const Duration(milliseconds: 50)); } }

  testWidgets('nhạc tự do: mở album, phát cả album, giữ giấy phép trong hàng đợi, lưu bài trên máy', (t) async {
    freeMusic = FreeMusic();
    await start(t, '/free-music', sizes['mobile 360']!, login: false);
    await settle(t);
    await t.tap(find.text('Album tự do'));
    await settle(t);
    expect(find.text('Giấy phép CC BY 4.0'), findsOneWidget);
    await t.tap(find.text('Bài 2'));
    await settle(t);
    expect(player.video!.id, 'alb/2.mp3');
    expect((player.video!.background, player.video!.syncs, player.video!.share), (true, false, false));
    expect(queue.items.length, 2);
    expect(Video.of(queue.items.first.v.brief).album!['license'], 'CC BY 4.0');
    expect(find.text('Album tự do · CC BY 4.0'), findsOneWidget);
    await t.tap(find.byTooltip('Yêu thích'));
    await settle(t);
    expect(freeMusic.has('alb/2.mp3'), isTrue);
    final again = FreeMusic();
    await again.load();
    expect(again.saved.single.url, 'https://archive.org/download/alb/2.mp3');
    expect(sync.ops, isEmpty);
    expect(t.takeException(), isNull);
    await finish(t);
  });

  test('nhạc tự do: không phát địa chỉ lạ', () async {
    expect(() => resolveVideo(Video.of({'source': 'free', 'id': 'x', 'title': 'x', 'url': 'https://evil.example/a.mp3'})), throwsA(anything));
  });

  testWidgets('trang nhạc có mục Nhạc tự do', (t) async {
    await start(t, '/music', sizes['mobile 360']!, login: false);
    await settle(t);
    expect(find.text('Nhạc tự do'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Album Album tự do')), findsWidgets);
    expect(t.takeException(), isNull);
    await finish(t);
  });
}
