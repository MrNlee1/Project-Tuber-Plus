import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/player/player.dart';

import 'fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('định dạng thời lượng, lượt xem, thời gian', () {
    expect(fmtDuration(65), '1:05');
    expect(fmtDuration(3723), '1:02:03');
    expect(fmtViews(0), 'Chưa có lượt xem');
    expect(fmtViews(1234), '1,2 N lượt xem');
    expect(fmtViews(null), '');
    expect(fmtAgo(DateTime(2026, 1, 1), DateTime(2026, 1, 3)), '2 ngày trước');
  });

  test('nhiều yêu cầu cùng bị 401 chỉ refresh một lần', () async {
    var refresh = 0;
    final store = MemStore()..m['refresh'] = 'r1';
    final api = Api(store: store, base: 'http://t', client: MockClient((r) async {
      if (r.url.path == '/auth/refresh') { refresh++; await Future<void>.delayed(const Duration(milliseconds: 20)); return http.Response(jsonEncode({'accessToken': 'moi$refresh', 'refreshToken': 'r${refresh + 1}'}), 200); }
      if (r.url.path == '/me') return http.Response(jsonEncode({'id': 'u'}), 200);
      return http.Response('{"message":"x"}', r.headers['authorization'] == 'Bearer moi2' ? 200 : 401);
    }));
    await api.restore();
    expect(refresh, 1);
    await Future.wait([api.get('/a'), api.get('/b'), api.get('/c')]);
    expect(refresh, 2);
    expect(store.m['refresh'], 'r3');
  });

  test('refresh bị từ chối: phiên hết hiệu lực, token bị xóa', () async {
    final store = MemStore()..m['refresh'] = 'r1';
    final api = Api(store: store, base: 'http://t', client: MockClient((_) async => http.Response('{"message":"het han"}', 401)));
    await api.restore();
    expect(api.signedIn, false);
    expect(store.m['refresh'], null);
  });

  test('trình phát: tự chọn 720p, xem tiếp, đổi chất lượng giữ vị trí, giữ phiên xem', () async {
    final log = <String>[], e = FakeEngine();
    final p = Player(e, Api(store: MemStore(), base: 'http://t', client: fakeServer(log: log)));
    await p.open(VideoDetail.of(video(1, pos: 40)));
    expect(e.log.first, 'open http://x/720');
    expect(e.start.inSeconds, 40);
    e.emit(pos: 50, dur: 100);
    await p.setQuality('360p');
    expect(e.log.where((x) => x.startsWith('open')).last, 'open http://x/360');
    expect(e.start.inSeconds, 50);
    await p.seekBy(-500);
    expect(e.log.last, 'seek 0');
    expect(log.where((x) => x.endsWith('/play')).length, 1);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await p.close();
    expect(log.where((x) => x.endsWith('/progress')).length, 1);
    expect(p.video, null);
  });

  test('engine web thích ứng thì dùng master playlist; xem gần hết thì phát lại từ đầu', () async {
    final e = FakeEngine()..adaptive = true;
    final p = Player(e, Api(store: MemStore(), base: 'http://t', client: fakeServer()));
    await p.open(VideoDetail.of(video(1, pos: 98)));
    expect(e.log.first, 'open http://x/master');
    expect(e.start, Duration.zero);
    await p.close();
  });
}
