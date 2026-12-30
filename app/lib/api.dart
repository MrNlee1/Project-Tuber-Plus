import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'brand.dart';
import 'models.dart';

class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// Nơi lưu khóa/giá trị; tách ra để test không cần plugin.
abstract class KeyStore {
  Future<String?> read(String k);
  Future<void> write(String k, String? v);
}

class SecureKeyStore implements KeyStore {
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> read(String k) async {
    if (_kept.containsKey(k)) return _kept[k];
    try { return await _s.read(key: k); } catch (_) { return null; }
  }
  @override
  Future<void> write(String k, String? v) => guard(k, v, () => v == null ? _s.delete(key: k) : _s.write(key: k, value: v));

  /// Bộ nhớ đầy thì giữ giá trị trong RAM để phần còn lại vẫn chạy, và báo người dùng một lần.
  final _kept = <String, String?>{};
  bool _told = false;
  void Function(String)? onFull;
  Future<void> guard(String k, String? v, Future<void> Function() save) async {
    try { await save(); _kept.remove(k); }
    catch (_) {
      _kept[k] = v;
      if (!_told) { _told = true; onFull?.call('Bộ nhớ của ứng dụng đã đầy. Thay đổi mới chỉ được giữ đến khi bạn đóng ứng dụng.'); }
    }
  }
}

class Api extends ChangeNotifier {
  Api({http.Client? client, KeyStore? store, String? base}) : base = base ?? Brand.apiBase, _http = client ?? http.Client(), store = store ?? SecureKeyStore();
  final http.Client _http;
  final KeyStore store;
  final String base;
  String? _access, _refresh;
  Json? me;

  /// Tài khoản dùng gần nhất trên máy. Vẫn còn khi phiên hết hạn, để giữ thay đổi chưa đồng bộ.
  String? userId;
  bool get expired => userId != null && _refresh == null && !_dismissed;
  bool _dismissed = false;
  void dismissExpired() { _dismissed = true; notifyListeners(); }
  Future<bool>? _refreshing;

  /// Tăng mỗi khi dữ liệu thư viện đổi, để các màn hình đang mở tải lại.
  final revision = ValueNotifier(0);
  bool get signedIn => _refresh != null;
  String? get accessToken => _access;

  /// Mã trong link chia sẻ (?ma=...), cần khi web và máy chủ khác địa chỉ, ví dụ web ở Netlify. Nhớ trên máy cho lần sau.
  String? _code;
  static const _built = String.fromEnvironment('MA'); // bản Android dựng cho người thân mang sẵn mã
  Map<String, String> get gate => {'x-ma': ?_code};
  Future<void> loadCode([Uri? from]) async {
    final m = (from ?? Uri.base).queryParameters['ma'];
    if (m != null && RegExp(r'^[\w-]{8,64}$').hasMatch(m)) { _code = m; await store.write('ma', m); } else { _code = await store.read('ma') ?? (_built.isEmpty ? null : _built); }
  }

  Future<void> restore() async {
    _refresh = await store.read('refresh');
    userId = await store.read('user');
    if (_refresh == null) { notifyListeners(); return; }
    try { me = jsonDecode(await store.read('me') ?? 'null'); } catch (_) {}
    notifyListeners();
    try { await loadMe(); } catch (_) {/* ngoại tuyến: giữ phiên, thử lại sau */}
  }

  Future<void> loadMe() async {
    me = await get('/me');
    await store.write('user', userId = me!['id']);
    await store.write('me', jsonEncode(me));
    notifyListeners();
  }

  Future<void> _setTokens(Json? t) async {
    _access = t?['accessToken'];
    _refresh = t?['refreshToken'];
    _dismissed = false;
    if (t == null) me = null;
    await store.write('refresh', _refresh);
    notifyListeners();
  }

  Future<void> login(String email, String password) async => _enter(await post('/auth/login', {'email': email, 'password': password}));
  Future<void> register(String name, String email, String password) async => _enter(await post('/auth/register', {'name': name, 'email': email, 'password': password}));
  /// Quên mã tài khoản cũ trước khi nhận token mới, để thay đổi chưa gửi của người trước không đi bằng token của người sau.
  Future<void> _enter(Json tokens) async { userId = null; notifyListeners(); await _setTokens(tokens); await loadMe(); revision.value++; }
  Future<void> _forgetUser() async { userId = null; await store.write('user', null); await store.write('me', null); await clearCache(); }
  Future<void> logout() async {
    final r = _refresh;
    await _forgetUser();
    await _setTokens(null);
    revision.value++;
    if (r != null) { try { await post('/auth/logout', {'refreshToken': r}); } catch (_) {} }
  }
  Future<void> deleteAccount(String password) async { await send('DELETE', '/me', {'password': password}); await store.write('sync:$userId', null); await _forgetUser(); await _setTokens(null); revision.value++; }

  /// Chỉ một lần refresh chạy tại một thời điểm, vì server coi token dùng lại là bị lộ.
  Future<bool> ensureFresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  Future<bool> _doRefresh() async {
    if (_refresh == null) return false;
    final saved = await store.read('refresh');
    if (saved != null) _refresh = saved; // tab khác của trình duyệt có thể vừa đổi token
    final r = await _http.post(Uri.parse('$base/auth/refresh'), headers: {'content-type': 'application/json', ...gate}, body: jsonEncode({'refreshToken': _refresh})).timeout(const Duration(seconds: 15));
    if (r.statusCode == 200) { await _setTokens(jsonDecode(utf8.decode(r.bodyBytes))); return true; }
    if (r.statusCode == 401) { await _setTokens(null); return false; } // giữ userId: dữ liệu chưa đồng bộ vẫn còn
    throw ApiError(r.statusCode, 'Máy chủ đang bận, hãy thử lại sau'); // lỗi máy chủ thì không đăng xuất
  }

  Future<dynamic> get(String path, [Map<String, Object?> q = const {}]) async {
    final keep = signedIn && (path == '/me/history' || path == '/me/likes' || path == '/me/continue' || path == '/me/playlists' || path.startsWith('/playlists/')) && (q['offset'] ?? 0) == 0 && '${q['q'] ?? ''}'.isEmpty;
    if (!keep) return send('GET', path, null, q);
    final key = 'cache:$userId:$path:${q['sort'] ?? ''}:${q['limit'] ?? ''}';
    try {
      final r = await send('GET', path, null, q);
      _cacheWrite(key, jsonEncode(r)).ignore();
      return r;
    } on ApiError catch (e) {
      final s = e.status == 0 ? await store.read(key) : null; // mất mạng: xem bản đã lưu
      if (s == null) rethrow;
      return jsonDecode(s);
    }
  }

  // Bản sao thư viện để xem khi mất mạng
  Future<List<String>> _cacheKeys() async { try { return [...jsonDecode(await store.read('cacheKeys') ?? '[]')]; } catch (_) { return []; } }
  Future<void> _cacheWrite(String key, String body) async {
    await store.write(key, body);
    final k = await _cacheKeys()..remove(key)..add(key);
    while (k.length > 40) { await store.write(k.removeAt(0), null); }
    await store.write('cacheKeys', jsonEncode(k));
  }
  Future<int> cacheBytes() async { var n = 0; for (final k in await _cacheKeys()) { n += (await store.read(k))?.length ?? 0; } return n; }
  Future<void> clearCache() async { for (final k in await _cacheKeys()) { await store.write(k, null); } await store.write('cacheKeys', null); }
  Future<dynamic> post(String path, [Json? body]) => send('POST', path, body);
  Future<dynamic> put(String path, [Json? body]) => send('PUT', path, body);
  Future<dynamic> patch(String path, Json body) => send('PATCH', path, body);
  Future<dynamic> delete(String path) => send('DELETE', path);

  Future<dynamic> send(String method, String path, [Json? body, Map<String, Object?> q = const {}]) async {
    final qs = {for (final e in q.entries) if (e.value != null) e.key: '${e.value}'};
    final uri = Uri.parse('$base$path').replace(queryParameters: qs.isEmpty ? null : qs);
    final isAuth = path.startsWith('/auth/');
    if (!isAuth && _access == null && _refresh != null) { try { await ensureFresh(); } on Exception {/* gửi tiếp, lỗi mạng sẽ báo bên dưới */} }
    http.Response r;
    try {
      final used = _access, who = userId;
      r = await _once(method, uri, body, isAuth);
      // Gửi lại đúng một lần. Nếu yêu cầu khác vừa làm mới token xong thì dùng luôn, không làm mới thêm.
      if (r.statusCode == 401 && !isAuth && _refresh != null && who == userId && (_access != null && _access != used || await ensureFresh())) r = await _once(method, uri, body, isAuth);
    } on TimeoutException {
      throw ApiError(0, 'Máy chủ phản hồi quá lâu');
    } on http.ClientException {
      throw ApiError(0, 'Không kết nối được máy chủ');
    }
    final text = utf8.decode(r.bodyBytes);
    if (r.statusCode < 300) return text.isEmpty ? null : jsonDecode(text);
    throw ApiError(r.statusCode, errorMessage(text, r.statusCode));
  }

  Future<http.Response> _once(String method, Uri uri, Json? body, bool isAuth) async {
    final req = http.Request(method, uri)..headers.addAll(gate);
    if (_access != null && !isAuth) req.headers['authorization'] = 'Bearer $_access';
    if (body != null) { req.headers['content-type'] = 'application/json'; req.body = jsonEncode(body); }
    return http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 20)));
  }

  static String errorMessage(String text, int status) {
    if (status == 429) return 'Bạn thao tác quá nhanh, hãy thử lại sau ít phút';
    try {
      final m = jsonDecode(text)['message'];
      return m is List ? m.join('\n') : '$m';
    } catch (_) { return 'Lỗi máy chủ ($status)'; }
  }

  Future<List<Video>> videos(String path, [Map<String, Object?> q = const {}]) async => [for (final j in (await get(path, q))['items']) Video.of(j)];
}
