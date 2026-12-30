import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/ktv.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/player/player.dart';
import 'package:tuber_plus/queue.dart';
import 'package:tuber_plus/sync.dart';
import 'package:tuber_plus/up_next.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeEngine e;
  late MemStore store;
  final said = <String>[];
  Set<int> broken = {};
  bool offline = false;
  Video v(int i) => Video.of(video(i));
  List<int> ids() => [for (final x in queue.items) int.parse(x.v.id.substring(1))];
  Future<void> settle([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> end() async { e.emit(); e.emit(playing: false, ended: true); await settle(); }

  setUp(() {
    said.clear(); broken = {}; offline = false;
    final base = fakeServer();
    store = MemStore();
    api = Api(store: store, base: 'http://t', client: MockClient((r) async {
      if (offline) throw http.ClientException('mất mạng');
      final m = RegExp(r'^/videos/v(\d+)$').firstMatch(r.url.path);
      if (m != null && broken.contains(int.parse(m[1]!))) return http.Response('{"message":"Video không còn"}', 404, headers: {'content-type': 'application/json; charset=utf-8'});
      return http.Response.fromStream(await base.send(http.Request(r.method, r.url)..bodyBytes = r.bodyBytes));
    }));
    e = FakeEngine();
    player = Player(e, api, yt: FakeEngine());
    ktv = Ktv(); queue = PlayQueue(); sync = SyncQueue(); upNext = UpNext(); autoNext.value = true;
    onNotice = said.add;
    wire();
    player.addListener(upNext.onPlayer);
  });
  tearDown(() async { player.removeListener(upNext.onPlayer); await player.close(); await settle(450); });

  test('10 video chạy lần lượt rồi hết', () async {
    await queue.playAll([for (var i = 1; i <= 10; i++) v(i)]);
    for (var i = 2; i <= 10; i++) { await end(); expect(player.video!.id, 'v$i'); expect(player.activeSessions, 1); }
    expect(queue.hasNext, false);
  });

  test('đang phát lẻ: phát tiếp theo chen ngay sau, thêm vào nằm cuối', () async {
    await player.open(VideoDetail.of(video(1)));
    queue..add(v(2))..add(v(3))..playNext(v(9));
    expect(ids(), [1, 9, 2, 3]);
    expect(queue.active, true);
    await end();
    expect(player.video!.id, 'v9');
  });

  test('đổi thứ tự và xóa mục ở giữa không làm đứt bài đang phát', () async {
    await queue.playAll([for (var i = 1; i <= 5; i++) v(i)], start: 2);
    final s = player.session;
    queue.move(4, 0);
    expect(ids(), [5, 1, 2, 3, 4]);
    expect(queue.current!.id, 'v3');
    queue.removeAt(1);
    expect((ids().join(), queue.current!.id, player.session == s), ('5234', 'v3', true));
    queue.removeAt(queue.index); // xóa chính bài đang phát: vẫn nghe hết rồi sang bài kế
    expect(player.session, s);
    await end();
    expect(player.video!.id, 'v4');
    queue.clear();
    expect(player.video!.id, 'v4');
  });

  test('lặp cả hàng đợi quay về đầu; lặp một bài phát lại đúng bài', () async {
    await queue.playAll([v(1), v(2)], start: 1);
    queue.setRepeat(Repeat.all);
    await end();
    expect(player.video!.id, 'v1');
    queue.setRepeat(Repeat.one);
    e.log.clear();
    await end();
    expect((player.video!.id, e.log.join(',')), ('v1', 'seek 0,play'));
    await queue.next(); // bấm bài sau thì vẫn sang bài
    expect(player.video!.id, 'v2');
  });

  test('trộn giữ bài đang phát, tắt trộn trả lại thứ tự gốc kể cả mục thêm sau', () async {
    await queue.playAll([for (var i = 1; i <= 8; i++) v(i)], start: 3);
    queue.setShuffle(true);
    expect((ids().first, ids().toSet().length), (4, 8));
    queue.add(v(9));
    queue.setShuffle(false);
    expect(ids(), [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(queue.current!.id, 'v4');
  });

  test('mục hỏng bị bỏ qua và có báo; tất cả hỏng thì dừng, không quay vòng', () async {
    broken = {2, 3};
    await queue.playAll([v(1), v(2), v(3), v(4)]);
    await end();
    expect(player.video!.id, 'v4');
    expect(said.where((s) => s.startsWith('Bỏ qua')).length, 2);
    broken = {5, 6};
    queue.setRepeat(Repeat.all);
    await queue.playAll([v(5), v(6)]).timeout(const Duration(seconds: 2));
  });

  test('trình phát báo lỗi sau khi mở: báo rồi sang mục sau đúng một lần', () async {
    await queue.playAll([v(1), v(2), v(3)]);
    e.emit(playing: false, error: 'hỏng');
    e.emit(playing: false, error: 'hỏng');
    await settle();
    expect(player.video!.id, 'v2');
  });

  test('mất mạng không coi video là hỏng', () async {
    await queue.playAll([v(1), v(2)]);
    offline = true;
    await end();
    expect(queue.items.every((x) => x.error == null), true);
    expect(said.last, contains('Mất mạng'));
  });

  test('mở lại ứng dụng: còn đủ mục, bài, vị trí, chế độ', () async {
    await queue.playAll([v(1), v(2), v(3)], start: 1);
    queue.setRepeat(Repeat.all);
    e.emit(pos: 42);
    await settle(450);
    final saved = jsonDecode(store.m['queue']!);
    expect((saved['index'], saved['positionS'], saved['repeat']), (1, 42, 'all'));
    e.emit(pos: 57); // không đổi gì trong hàng đợi, chỉ xem tiếp rồi đóng
    await player.close();
    await settle(450);
    final q = queue = PlayQueue();
    await q.restore();
    expect((ids().join(), q.index, q.repeat, q.savedPosition), ('123', 1, Repeat.all, 57));
    await q.resume();
    expect((player.video!.id, e.start.inSeconds), ('v2', 57));
  });

  test('hết hàng đợi mới tới video liên quan; hủy hoặc hẹn dừng thì đứng yên', () async {
    await queue.playAll([v(1), v(2)]);
    expect(upNext.next!.id, 'v2');
    await end();
    await end();
    expect(['v3', 'v4', 'v5', 'v6'], contains(player.video!.id));
    final now = player.video!.id;
    upNext.cancel();
    await end();
    expect(player.video!.id, now);
    await queue.playAll([v(1), v(2)]);
    player.setSleep(null, atEnd: true);
    await end();
    expect((player.video!.id, player.sleepAtEnd), ('v1', false));
  });

  test('file trên máy không có trong hàng đợi gửi lên máy chủ', () async {
    store.m['refresh'] = 'r1';
    await api.restore();
    await sync.attach();
    offline = true;
    queue..add(v(1))..add(Video.of({'source': 'local', 'id': 'local:x', 'title': 'bí mật.mp4', 'channel': {'id': '', 'name': ''}}));
    await settle(450);
    expect(jsonEncode(sync.ops.map((o) => o.toJson()).toList()), isNot(contains('bí mật')));
    expect(store.m['queue'], contains('bí mật'));
  });
}
