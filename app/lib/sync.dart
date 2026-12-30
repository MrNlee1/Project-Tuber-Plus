import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'app_state.dart';
import 'models.dart';

String newId() {
  final r = Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

enum OpState { pending, syncing, failed }

class Op {
  Op(this.id, this.type, this.at, this.data, {this.merge, this.state = OpState.pending, this.error});
  Op.of(Json j) : this(j['id'], j['type'], j['at'], Json.from(j['data']), merge: j['merge'], state: j['failed'] == true ? OpState.failed : OpState.pending, error: j['error']);
  final String id, type, at;
  final Json data;
  final String? merge;
  OpState state;
  String? error;
  Json toJson() => {'id': id, 'type': type, 'at': at, 'data': data, 'merge': merge, 'failed': state == OpState.failed, 'error': error};
}

/// Hàng đồng bộ: mọi thay đổi thư viện ghi xuống máy trước rồi mới gửi. Mất mạng hay hết phiên đều không mất dữ liệu.
/// Mỗi thao tác có mã riêng nên gửi lại không chạy hai lần; quy tắc khi hai thiết bị sửa cùng lúc nằm ở máy chủ.
class SyncQueue extends ChangeNotifier {
  List<Op> _ops = [];
  String? _user;
  bool _busy = false;
  DateTime? lastSync;
  Timer? _retry;
  int _wait = 5;

  List<Op> get ops => List.unmodifiable(_ops);
  int get waiting => _ops.where((o) => o.state != OpState.failed).length;
  List<Op> get failed => [for (final o in _ops) if (o.state == OpState.failed) o];
  bool get busy => _busy;

  static String _key(String user) => 'sync:$user';
  Future<void> _save(String user, List<Op> ops) => api.store.write(_key(user), ops.isEmpty ? null : jsonEncode(ops));

  /// Nạp hàng của tài khoản hiện tại. Mỗi tài khoản một hàng riêng, không gửi nhầm sang người khác.
  Future<void> attach() async {
    final u = api.userId;
    if (u == _user) return;
    _user = u;
    _retry?.cancel();
    _ops = [];
    if (u != null) {
      final mine = _ops;
      try { final s = await api.store.read(_key(u)); if (s != null) mine.insertAll(0, [for (final j in jsonDecode(s)) Op.of(j)]); } catch (_) {}
    }
    notifyListeners();
    unawaited(flush());
  }

  Future<String> deviceId() async {
    final s = await api.store.read('device');
    if (s != null) return s;
    final n = newId();
    await api.store.write('device', n);
    return n;
  }

  /// [merge]: thao tác mới cùng khóa thay cho thao tác cũ chưa gửi (ví dụ vị trí xem của một video).
  void add(String type, Json data, {String? merge}) {
    if (!api.signedIn || api.userId == null) return;
    if (merge != null) _ops.removeWhere((o) => o.merge == merge && o.state != OpState.syncing);
    _ops.add(Op(newId(), type, DateTime.now().toUtc().toIso8601String(), data, merge: merge));
    _save(api.userId!, _ops).ignore();
    notifyListeners();
    flush();
  }

  Future<void> flush() async {
    if (_busy || !api.signedIn || api.userId == null || api.userId != _user) return;
    final ops = _ops, user = _user!, batch = ops.where((o) => o.state == OpState.pending).take(50).toList();
    if (batch.isEmpty) return;
    _busy = true;
    _retry?.cancel();
    for (final o in batch) { o.state = OpState.syncing; }
    notifyListeners();
    var again = false, reload = false;
    try {
      final r = await api.post('/me/sync', {'deviceId': await deviceId(), 'sentAt': DateTime.now().toUtc().toIso8601String(), 'ops': [for (final o in batch) {...o.data, 'op': o.id, 'type': o.type, 'at': o.at}]});
      final by = {for (final x in r['results']) x['op']: x};
      for (final o in batch) {
        final x = by[o.id];
        if (x == null || x['status'] == 'retry') { o.state = OpState.pending; again = true; continue; }
        if (x['status'] == 'rejected') { o..state = OpState.failed..error = '${x['message'] ?? 'Máy chủ từ chối'}'; notice('Không đồng bộ được: ${o.error}'); }
        else { ops.remove(o); if (x['status'] == 'gone') notice('Playlist đã bị xóa ở thiết bị khác'); }
        if (o.type != 'progress' && o.type != 'queue' && o.type != 'setting') reload = true;
      }
      if (!again) { _wait = 5; lastSync = DateTime.now(); }
    } on ApiError catch (e) {
      final bad = e.status == 400 || e.status == 403 || e.status == 413;
      for (final o in batch) { o.state = bad ? OpState.failed : OpState.pending; if (bad) o.error = e.message; }
      again = !bad && e.status != 401; // 401: chờ đăng nhập lại, dữ liệu vẫn giữ
    } catch (_) {
      for (final o in batch) { o.state = OpState.pending; }
      again = true;
    }
    // Lô vừa gửi hỏng có thể đã bị thao tác mới hơn cùng khóa thay thế: bỏ bản cũ.
    ops.removeWhere((o) => o.merge != null && o.state == OpState.pending && ops.lastWhere((x) => x.merge == o.merge) != o);
    _busy = false;
    await _save(user, ops); // tài khoản có thể đã đổi trong lúc gửi: lưu đúng hàng của người gửi
    if (user != _user) return flush();
    notifyListeners();
    if (reload) api.revision.value++;
    if (again) { _retry = Timer(Duration(seconds: _wait), flush); _wait = min(_wait * 2, 300); }
    else if (_ops.any((o) => o.state == OpState.pending)) { return flush(); }
  }

  void retryFailed() { for (final o in failed) { o..state = OpState.pending..error = null; } notifyListeners(); flush(); }
  void discardFailed() { _ops.removeWhere((o) => o.state == OpState.failed); if (_user != null) _save(_user!, _ops).ignore(); notifyListeners(); }
  Future<void> forget(String user) => api.store.write(_key(user), null);
  @override
  void dispose() { _retry?.cancel(); super.dispose(); }
}

/// Các thay đổi thư viện. Giao diện chỉ gọi vào đây.
abstract final class Lib {
  static Json _ref(Video v) => {'source': v.source, 'id': v.id};
  static void like(Video v, bool on) => sync.add('like', {..._ref(v), 'on': on}, merge: 'like|${v.id}');
  static void progress(Video v, double pos) { if (api.me?['saveHistory'] != false) sync.add('progress', {..._ref(v), 'positionS': pos}, merge: 'progress|${v.id}'); }
  static void removeHistory(Video v) => sync.add('history.remove', _ref(v));
  static void clearHistory() => sync.add('history.clear', {});
  static String createPlaylist(String title, {String description = ''}) { final id = newId(); sync.add('playlist.create', {'playlist': id, 'title': title, 'description': description}); return id; }
  static void editPlaylist(String id, {String? title, String? description, String? visibility}) => sync.add('playlist.edit', {'playlist': id, 'title': ?title, 'description': ?description, 'visibility': ?visibility});
  static void removePlaylist(String id) => sync.add('playlist.remove', {'playlist': id});
  static void inPlaylist(String id, Video v, bool on) => sync.add(on ? 'playlist.add' : 'playlist.drop', {'playlist': id, ..._ref(v)});
  static void movePlaylistItem(String id, Video v, Video? after) => sync.add('playlist.move', {'playlist': id, ..._ref(v), 'after': after == null ? null : _ref(after)});
  static void setting(String key, Object? value) => sync.add('setting', {'key': key, 'value': value}, merge: 'setting|$key');
}
