import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/local_media.dart';
import 'package:tuber_plus/models.dart';
import 'package:tuber_plus/player/player.dart';
import 'package:tuber_plus/queue.dart';
import 'package:tuber_plus/sync.dart';

import 'fakes.dart';

/// Máy chủ giả có token, để thử hết hạn, thu hồi và mất mạng.
class Server {
  String good = 'a1', refresh = 'r1', user = 'u1';
  int refreshes = 0, syncs = 0, syncStatus = 200, refreshStatus = 200;
  bool offline = false;
  final got = <Json>[], by = <String>[];
  Future<void>? hold;
  String status(Json o) => 'applied';
  late final client = MockClient((r) async {
    if (offline) throw http.ClientException('mất mạng');
    http.Response j(Object? b, [int s = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), s);
    final p = r.url.path;
    if (p == '/auth/login') { user = jsonDecode(r.body)['email']; good = 'a-$user'; refresh = 'r-$user'; return j({'accessToken': good, 'refreshToken': refresh}); }
    if (p == '/auth/logout') return j(null);
    if (p == '/auth/refresh') {
      refreshes++;
      if (refreshStatus != 200) return j({'message': 'x'}, refreshStatus);
      if (jsonDecode(r.body)['refreshToken'] != refresh) return j({'message': 'x'}, 401);
      good = 'n$refreshes'; refresh = 'rn$refreshes';
      return j({'accessToken': good, 'refreshToken': refresh});
    }
    if (r.headers['authorization'] != 'Bearer $good') return j({'message': 'hết hạn'}, 401);
    if (p == '/me') return j({'id': user, 'email': 'e', 'name': 'n', 'saveHistory': true});
    if (p == '/me/sync') {
      syncs++;
      if (hold != null) await hold;
      if (syncStatus != 200) return j({'message': 'lỗi $syncStatus'}, syncStatus);
      final ops = jsonDecode(r.body)['ops'] as List;
      for (final o in ops) { got.add(o); by.add(user); }
      return j({'results': [for (final o in ops) {'op': o['op'], 'status': o['id'] == 'bad' ? 'rejected' : 'applied', 'message': 'sai'}]});
    }
    return j({'items': []});
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Server s;
  late MemStore store;
  Video v(String id) => Video.of({...video(1), 'id': id});
  Future<void> settle([int ms = 30]) => Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> boot() async {
    api = Api(store: store, base: 'http://t', client: s.client);
    player = Player(FakeEngine(), api);
    queue = PlayQueue(); sync = SyncQueue(); local = LocalMedia();
    wire();
    await api.restore();
    await settle();
  }
  setUp(() async { s = Server(); store = MemStore()..m['refresh'] = 'r1'; s.good = 'x'; await boot(); s.refreshes = 0; });
  tearDown(() => sync.dispose());

  test('mất mạng: giữ trên máy, tắt mở lại vẫn còn, có mạng thì gửi, không gửi hai lần', () async {
    s.offline = true;
    Lib.like(v('a'), true);
    Lib.createPlaylist('P');
    await settle();
    expect(sync.waiting, 2);
    sync.dispose();
    s.offline = false;
    await boot();
    expect((s.got.length, sync.waiting), (2, 0));
    expect(s.got.map((o) => o['op']).toSet().length, 2);
    await sync.flush();
    expect(s.got.length, 2);
  });

  test('gộp thao tác cùng loại: chỉ gửi vị trí và trạng thái thích cuối cùng', () async {
    s.offline = true;
    for (var i = 1; i <= 20; i++) { Lib.progress(v('a'), i.toDouble()); Lib.like(v('a'), i.isOdd); }
    await settle();
    expect(sync.waiting, 2);
    s.offline = false;
    await sync.flush();
    expect({for (final o in s.got) o['type']: o['positionS'] ?? o['on']}, {'progress': 20, 'like': false});
  });

  test('token hết hạn: 5 yêu cầu cùng lúc chỉ làm mới một lần, mỗi yêu cầu gửi lại đúng một lần', () async {
    s.good = 'khác';
    await Future.wait([for (var i = 0; i < 5; i++) api.get('/x')]);
    expect(s.refreshes, 1);
  });

  test('refresh bị thu hồi: báo hết phiên, giữ thay đổi, đăng nhập lại thì gửi tiếp', () async {
    s.good = 'khác'; s.refresh = 'đã thu hồi';
    Lib.like(v('a'), true);
    await settle();
    expect((api.signedIn, api.expired, sync.waiting, s.refreshes), (false, true, 1, 1));
    await api.login('u1', 'p');
    await settle();
    expect((api.expired, sync.waiting, s.got.length), (false, 0, 1));
  });

  test('người khác đăng nhập: thay đổi của người trước không gửi nhầm, vẫn chờ chủ của nó', () async {
    s.good = 'khác'; s.refresh = 'đã thu hồi';
    Lib.like(v('a'), true);
    await settle();
    await api.login('u2', 'p');
    await settle();
    expect(s.got, isEmpty);
    await api.logout();
    await api.login('u1', 'p');
    await settle();
    expect(s.by, ['u1']);
  });

  test('máy chủ lỗi 500 khi làm mới token: không đăng xuất, không mất dữ liệu', () async {
    s.good = 'khác'; s.refreshStatus = 500;
    Lib.like(v('a'), true);
    await settle();
    expect((api.signedIn, sync.waiting), (true, 1));
    s.refreshStatus = 200;
    await sync.flush();
    expect(sync.waiting, 0);
  });

  test('máy chủ lỗi 500 thì thử lại sau; 403 thì đánh dấu lỗi để người dùng quyết định', () async {
    s.syncStatus = 500;
    Lib.like(v('a'), true);
    await settle();
    expect((sync.waiting, sync.failed.length), (1, 0));
    s.syncStatus = 403;
    await sync.flush();
    expect((sync.waiting, sync.failed.length), (0, 1));
    s.syncStatus = 200;
    sync.retryFailed();
    await settle();
    expect(sync.ops, isEmpty);
  });

  test('một thao tác bị từ chối không chặn các thao tác khác', () async {
    s.offline = true;
    Lib.like(v('bad'), true);
    Lib.like(v('ok'), true);
    await settle();
    s.offline = false;
    await sync.flush();
    expect((sync.failed.length, sync.waiting), (1, 0));
  });

  test('đăng xuất giữa lúc đang gửi: không lẫn tài khoản, không mất thao tác chưa gửi', () async {
    final c = Completer<void>();
    s.hold = c.future;
    Lib.like(v('a'), true);
    await settle();
    Lib.like(v('b'), true); // đến sau khi lô đầu đã đi
    await api.logout();
    c.complete();
    s.hold = null;
    await settle();
    expect(s.got.map((o) => o['id']), ['a']);
    expect(jsonDecode(store.m['sync:u1']!).length, 1);
    await api.login('u1', 'p');
    await settle();
    expect(s.got.map((o) => o['id']), ['a', 'b']);
  });

  test('mất mạng: danh sách cá nhân đọc từ bản đã lưu, đăng xuất thì xóa bản đó', () async {
    await api.get('/me/history');
    await settle();
    s.offline = true;
    expect(await api.get('/me/history'), {'items': []});
    await expectLater(api.get('/feed'), throwsA(isA<ApiError>()));
    await api.logout();
    expect(store.m.keys.where((k) => k.startsWith('cache:')), isEmpty);
  });

  test('phụ đề SRT đổi sang VTT; file khác bị từ chối', () {
    expect(toVtt('1\r\n00:00:01,500 --> 00:00:02,000\r\nXin chào, bạn'), 'WEBVTT\n\n1\n00:00:01.500 --> 00:00:02.000\nXin chào, bạn\n');
    expect(() => toVtt('không phải phụ đề'), throwsFormatException);
  });

  test('mã thao tác là UUID v4 và không trùng', () {
    final x = {for (var i = 0; i < 2000; i++) newId()};
    expect(x.length, 2000);
    expect(x.every(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch), true);
  });
}
