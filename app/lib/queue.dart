import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'app_state.dart';
import 'models.dart';

enum Repeat { off, all, one }

class QueueItem {
  QueueItem(this.v, this.rank);
  final Video v;
  /// Thứ tự gốc, để tắt trộn thì trở lại như cũ.
  int rank;
  String? error;
}

/// Hàng đợi phát, tách hẳn khỏi playlist: sửa ở đây không đụng tới playlist nào. Lưu trên máy để mở lại app vẫn còn.
class PlayQueue extends ChangeNotifier {
  final items = <QueueItem>[];
  int index = -1;
  Repeat repeat = Repeat.off;
  bool shuffle = false;
  int _gen = 0, _fails = 0;
  final _rnd = Random();

  Video? get current => index >= 0 && index < items.length ? items[index].v : null;
  bool get active => current != null && player.isCurrent(current!.id);
  bool get _oneActive => repeat == Repeat.one && active;

  int? _after({required bool wrap}) => items.isEmpty ? null : index + 1 < items.length ? index + 1 : wrap ? 0 : null;
  Video? get upcoming { final i = _oneActive ? index : _after(wrap: repeat == Repeat.all); return i == null ? null : items[i].v; }
  bool get hasNext => _after(wrap: repeat == Repeat.all) != null;
  bool get hasPrev => index > 0 || repeat == Repeat.all && items.isNotEmpty;

  void _rerank() { final s = [...items]..sort((a, b) => a.rank - b.rank); for (final (i, x) in s.indexed) { x.rank = i * 1000; } }
  QueueItem _insert(int at, Video v, {required bool afterCurrent}) {
    _rerank();
    final x = QueueItem(v, afterCurrent && index >= 0 ? items[index].rank + 1 : items.length * 1000);
    items.insert(at, x);
    return x;
  }
  /// Đang phát lẻ một video mà hàng đợi trống: video đó đứng đầu hàng đợi.
  void _seed() { final v = player.video; if (items.isEmpty && v != null && player.owner == null) { items.add(QueueItem(v, 0)); index = 0; } }

  void add(Video v) { _seed(); _insert(items.length, v, afterCurrent: false); _changed(); }
  void addAll(List<Video> vs) { _seed(); for (final v in vs) { _insert(items.length, v, afterCurrent: false); } _changed(); }
  void playNext(Video v) { _seed(); _insert(index + 1, v, afterCurrent: true); _changed(); }
  Future<void> playNow(Video v) { _insert(index + 1, v, afterCurrent: true); return jump(index + 1); }
  Future<void> playAll(List<Video> vs, {int start = 0, bool shuffled = false, bool resume = false}) async {
    if (vs.isEmpty) return;
    items..clear()..addAll([for (final (i, v) in vs.indexed) QueueItem(v, i * 1000)]);
    index = shuffled ? _rnd.nextInt(vs.length) : start;
    shuffle = false;
    if (shuffled) setShuffle(true);
    savedPosition = 0;
    await jump(index, resume: resume);
  }

  void removeAt(int i) { items.removeAt(i); if (i <= index) index--; _changed(); }
  void move(int from, int to) {
    final cur = index >= 0 ? items[index] : null, x = items.removeAt(from);
    items.insert(to, x);
    if (cur != null) index = items.indexOf(cur);
    if (!shuffle) { for (final (i, y) in items.indexed) { y.rank = i * 1000; } }
    _changed();
  }
  /// Video đang phát vẫn phát tiếp.
  void clear() { items.clear(); index = -1; _changed(); }

  void setRepeat(Repeat r) { repeat = r; _changed(); }
  void setShuffle(bool on) {
    if (on == shuffle) return;
    shuffle = on;
    final cur = index >= 0 ? items[index] : null;
    if (on) { items.shuffle(_rnd); if (cur != null) items..remove(cur)..insert(0, cur); } else { items.sort((a, b) => a.rank - b.rank); }
    if (cur != null) index = items.indexOf(cur);
    _changed();
  }

  Future<void> jump(int i, {bool resume = false}) async { _fails = 0; if (!await _playAt(i, resume: resume)) await next(); }

  /// Phát mục sau. Mục hỏng thì báo và bỏ qua. false: hết hàng đợi.
  Future<bool> next({bool auto = false}) async {
    if (auto && _oneActive) { await player.replay(); return true; }
    while (_fails < items.length) {
      final i = _after(wrap: repeat == Repeat.all);
      if (i == null) return false;
      if (await _playAt(i, resume: false)) return true;
    }
    return false;
  }
  Future<void> prev() async {
    if (player.position.value.inSeconds > 5 || !hasPrev || !active) return player.seek(Duration.zero);
    _fails = 0;
    await _playAt(index > 0 ? index - 1 : items.length - 1, resume: false);
  }

  /// Phát tiếp hàng đợi đã lưu, đúng vị trí cũ.
  Future<void> resume() async { _fails = 0; if (items.isNotEmpty && !await _playAt(max(index, 0), resume: true)) await next(); }

  Future<bool> _playAt(int i, {required bool resume}) async {
    final g = ++_gen, x = items[i];
    index = i;
    if (!resume) savedPosition = 0;
    _changed();
    try {
      final d = await resolveVideo(x.v);
      if (g != _gen) return true; // người dùng đã chọn bài khác
      if (d.status != 'ready' || !d.playable) throw ApiError(404, 'không phát được ở đây');
      final from = player.video;
      if (from != null) upNext.onMove?.call(from, d);
      if (resume && savedPosition > 5) d.positionS = savedPosition;
      x.error = null;
      if (player.isCurrent(d.id)) { await player.replay(); } else { await player.open(d, resume: resume); }
      return true;
    } on ApiError catch (e) {
      if (g != _gen) return true;
      if (e.status == 0) { notice('Mất mạng, hàng đợi tạm dừng'); return true; } // mất mạng thì không coi là video hỏng
      _failed(x, e.message);
      return false;
    }
  }
  void _failed(QueueItem x, String why) { _fails++; x.error = why; notice('Bỏ qua "${x.v.title}": $why'); notifyListeners(); }

  /// Trình phát báo lỗi sau khi đã mở (ví dụ YouTube chặn nhúng).
  Future<void> playbackFailed(String why) async { if (!active) return; _failed(items[index], why); await next(); }
  void playbackOk() => _fails = 0;

  // Lưu và khôi phục
  double savedPosition = 0;
  Timer? _save;
  bool _dirtySync = false;
  void _changed() { notifyListeners(); _dirtySync = true; persist(); }
  /// Ghi nhớ vị trí ngay lúc này, kể cả khi trình phát sắp đóng.
  void mark() { if (!active) return; savedPosition = player.position.value.inMilliseconds / 1000; persist(); }
  void persist() { _save ??= Timer(const Duration(milliseconds: 400), () { _save = null; _write(); }); }
  Json toJson() => {'items': [for (final x in [...items].take(500)) {...x.v.brief, 'rank': x.rank}], 'index': index, 'positionS': active ? player.position.value.inMilliseconds / 1000 : savedPosition, 'repeat': repeat.name, 'shuffle': shuffle};
  void _write() {
    final j = toJson();
    savedPosition = j['positionS'];
    api.store.write('queue', jsonEncode(j)).ignore();
    if (_dirtySync) { _dirtySync = false; sync.add('queue', {'data': {...j, 'items': [for (final x in j['items'] as List) if (x['source'] != 'local') x]}}, merge: 'queue'); } // file trên máy không rời khỏi máy
  }
  void load(Json j) {
    items..clear()..addAll([for (final x in j['items'] as List) QueueItem(Video.of(x), (x['rank'] as num?)?.toInt() ?? 0)]);
    index = (j['index'] as num).toInt().clamp(-1, items.length - 1);
    savedPosition = (j['positionS'] as num?)?.toDouble() ?? 0;
    repeat = Repeat.values.asNameMap()[j['repeat']] ?? Repeat.off;
    shuffle = j['shuffle'] == true;
    notifyListeners();
  }
  Future<void> restore() async {
    try { final s = await api.store.read('queue'); if (s != null) load(jsonDecode(s)); } catch (_) {/* dữ liệu cũ hỏng: bắt đầu trống */}
  }
  /// Lấy hàng đợi của thiết bị khác. Chỉ chạy khi người dùng bấm; hàng đợi đang phát trên máy này không tự bị thay.
  Future<String?> takeFromOther() async {
    final q = (await api.get('/me/queue', {'device': await sync.deviceId()}))['queue'];
    if (q == null) return null;
    load(q['data']);
    persist();
    return q['device'];
  }
  @override
  void dispose() { _save?.cancel(); super.dispose(); }
}
