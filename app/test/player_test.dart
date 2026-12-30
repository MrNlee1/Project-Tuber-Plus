import 'package:tuber_plus/player/youtube_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/player/player.dart';

import 'fakes.dart';

VideoDetail yt(String id) => VideoDetail.of({'source': 'youtube', 'id': id, 'title': id, 'channel': {'id': 'x', 'name': 'K'}});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine a, b;
  late Player p;
  setUp(() { a = FakeEngine(); b = FakeEngine(); p = Player(a, Api(store: MemStore(), base: 'http://t', client: fakeServer()), yt: b); });
  tearDown(() => p.close());

  test('mỗi lần mở có mã phiên riêng; mở lại đúng video đang phát thì giữ phiên', () async {
    await p.open(VideoDetail.of(video(1)));
    final s1 = p.session;
    a.emit(pos: 5);
    await p.open(VideoDetail.of(video(1)));
    expect(p.session, s1);
    expect(a.log.where((x) => x.startsWith('open')).length, 1);
    await p.open(VideoDetail.of(video(2)));
    expect(p.session, isNot(s1));
  });

  test('đổi qua lại kho và YouTube: nguồn cũ đóng trước khi nguồn mới mở, luôn một phiên', () async {
    for (var i = 0; i < 5; i++) {
      await p.open(VideoDetail.of(video(i)));
      expect((a.loaded, b.loaded, p.activeSessions), (true, false, 1));
      await p.open(yt('abc1234567$i'));
      expect((a.loaded, b.loaded, p.activeSessions), (false, true, 1));
    }
  });

  test('bấm liên tiếp 10 video khi máy chậm: chỉ video cuối được phát', () async {
    a.openDelay = b.openDelay = const Duration(milliseconds: 15);
    final all = [for (var i = 0; i < 10; i++) p.open(i.isEven ? VideoDetail.of(video(i)) : yt('abc1234567$i'))];
    await Future.wait(all);
    expect(p.video!.id, 'abc12345679');
    expect(p.activeSessions, 1);
    expect(b.loaded, true);
    expect(b.session, p.session);
  });

  test('tín hiệu đến muộn của phiên cũ bị bỏ qua', () async {
    await p.open(VideoDetail.of(video(1)));
    final old = p.session;
    await p.open(VideoDetail.of(video(2)));
    a.emit(from: old, pos: 99, ended: true, playing: false);
    expect(p.state.ended, false);
    expect(p.position.value, Duration.zero);
    a.emit(from: p.session, pos: 3);
    expect(p.position.value.inSeconds, 3);
    b.emit(pos: 50); // engine không giữ phiên
    expect(p.position.value.inSeconds, 3);
  });

  test('đóng khi đang mở dở: không còn gì phát', () async {
    a.openDelay = const Duration(milliseconds: 20);
    final f = p.open(VideoDetail.of(video(1)));
    await p.close();
    await f;
    expect((p.video, p.session, p.activeSessions), (null, null, 0));
  });

  test('phụ đề tắt sẵn, không tự bật cho video sau, nhớ ngôn ngữ đã chọn', () async {
    await p.open(VideoDetail.of(video(1)));
    expect(p.subtitle, null);
    p.setSubtitle(p.video!.subtitles.first);
    expect(p.subLang, 'vi');
    await p.open(VideoDetail.of(video(2)));
    expect(p.subtitle, null);
    expect(p.toggleSubtitle(), true);
    expect(p.subtitle!.lang, 'vi');
    await p.open(VideoDetail.of({...video(3), 'playback': {'hlsUrl': 'http://x/m'}}));
    expect(p.toggleSubtitle(), false);
  });

  test('ẩn ứng dụng: nội dung không có quyền phát nền thì dừng, có quyền thì phát tiếp', () async {
    await p.open(VideoDetail.of(video(1)));
    a.emit();
    p.didChangeAppLifecycleState(AppLifecycleState.hidden);
    expect(a.log, isNot(contains('pause')));
    await p.open(VideoDetail.of({...video(2)}..remove('permissions')));
    a.emit();
    p.didChangeAppLifecycleState(AppLifecycleState.hidden);
    expect(a.log, contains('pause'));
  });

  test('thử lại sau lỗi: mở lại từ chỗ đang xem', () async {
    await p.open(VideoDetail.of(video(1)));
    final first = p.session;
    p.position.value = const Duration(seconds: 12);
    await p.retry();
    expect(p.session, isNot(first));
    expect(p.position.value, const Duration(seconds: 12));
  });

  test('bộ nhớ đầy: vẫn đọc lại được trong phiên, chỉ báo một lần', () async {
    final s = SecureKeyStore(), said = <String>[];
    s.onFull = said.add;
    await s.guard('a', '1', () async => throw Exception('đầy'));
    await s.guard('b', '2', () async => throw Exception('đầy'));
    expect([await s.read('a'), await s.read('b')], ['1', '2']);
    expect(said.length, 1);
  });

  testWidgets('hẹn giờ tắt dừng phát đúng lúc; bỏ hẹn thì thôi', (t) async {
    await t.runAsync(() => p.open(VideoDetail.of(video(1))));
    a.emit();
    p.setSleep(const Duration(minutes: 15));
    p.setSleep(null);
    await t.pump(const Duration(minutes: 16));
    expect(a.log, isNot(contains('pause')));
    p.setSleep(const Duration(minutes: 15));
    await t.pump(const Duration(minutes: 14));
    expect(a.log, isNot(contains('pause')));
    await t.pump(const Duration(minutes: 2));
    expect(a.log, contains('pause'));
    expect(p.sleepAt, null);
    await t.runAsync(p.close);
  });

  test('YouTube tự lặp lại video: nhận ra là đã hết; tua bình thường thì không', () {
    Duration ms(int v) => Duration(milliseconds: v);
    expect(wrapped(ms(51500), ms(300), ms(52000)), isTrue);
    expect(wrapped(ms(30000), ms(300), ms(52000)), isFalse); // tua về đầu từ giữa bài
    expect(wrapped(ms(51500), ms(20000), ms(52000)), isFalse);
    expect(wrapped(ms(0), ms(300), Duration.zero), isFalse); // chưa biết độ dài
  });
}
