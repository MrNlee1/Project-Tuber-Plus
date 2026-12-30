import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'app_state.dart';
import 'local_files.dart';
import 'models.dart';
import 'tags.dart';

/// SRT hoặc VTT thành VTT. Báo FormatException nếu không có mốc thời gian nào.
String toVtt(String text) {
  final t = text.replaceAll('\uFEFF', '').replaceAll(RegExp(r'\r\n?'), '\n').trim();
  if (!RegExp(r'\d\d:\d\d[.,]\d{3}\s*-->').hasMatch(t)) throw const FormatException('File không phải phụ đề SRT hoặc VTT');
  if (t.startsWith('WEBVTT')) return t;
  return 'WEBVTT\n\n${t.replaceAllMapped(RegExp(r'(\d\d:\d\d:\d\d),(\d{3})'), (m) => '${m[1]}.${m[2]}')}\n';
}

class LocalItem {
  LocalItem({required this.id, required this.name, required this.size, required this.added, this.path, this.duration, this.thumb, this.audio = false, this.name2, this.artist, this.album, this.position = 0, this.favorite = false});
  LocalItem.of(Json j) : this(id: j['id'], name: j['name'], size: j['size'], added: DateTime.parse(j['added']), path: j['path'], duration: (j['duration'] as num?)?.toDouble(), thumb: j['thumb'], audio: j['audio'] == true, name2: j['title'], artist: j['artist'], album: j['album'], position: (j['position'] as num?)?.toDouble() ?? 0, favorite: j['favorite'] == true);
  final String id, name;
  final int size;
  final DateTime added;
  final String? path;
  double? duration;
  String? thumb, name2, artist, album;
  bool audio, favorite;
  double position;
  LocalFile? file;
  String get format => name.contains('.') ? name.split('.').last.toUpperCase() : '?';
  String get title => name2 ?? name.replaceAll(RegExp(r'\.[^.]+$'), '');
  Json toJson() => {'id': id, 'name': name, 'size': size, 'added': added.toIso8601String(), 'path': path, 'duration': duration, 'thumb': thumb, 'audio': audio, 'title': name2, 'artist': artist, 'album': album, 'position': position, 'favorite': favorite};
  Video get video => Video.of(_json);
  Json get _json => {'source': 'local', 'id': id, 'title': title, 'kind': audio ? 'audio' : 'video', 'durationS': duration, 'thumbnailUrl': thumb, 'positionS': position, 'visibility': 'private', 'channel': {'id': '', 'name': artist ?? 'File trên máy'}, 'permissions': {'background': true}};
}

/// File người dùng tự chọn. Không quét máy, không tải lên; danh sách và playlist ở đây chỉ nằm trên thiết bị này.
class LocalMedia extends ChangeNotifier {
  final items = <LocalItem>[];
  final playlists = <String, List<String>>{};
  bool busy = false;

  LocalItem? find(String id) => items.where((x) => x.id == id).firstOrNull;
  /// Mất quyền đọc (tải lại trang web): cần chọn lại file. Vị trí xem và yêu thích vẫn còn.
  bool ready(LocalItem x) => x.file != null;

  Future<void> restore() async {
    try {
      final j = jsonDecode(await api.store.read('local') ?? '{}');
      for (final x in j['items'] ?? const []) { final i = LocalItem.of(x); i.file = openLocal(i.path, i.name, i.size); items.add(i); }
      for (final e in (j['playlists'] as Map? ?? const {}).entries) { playlists[e.key] = [...e.value]; }
    } catch (_) {/* dữ liệu cũ hỏng: bắt đầu trống */}
  }
  void _changed() { notifyListeners(); api.store.write('local', jsonEncode({'items': items, 'playlists': playlists})).ignore(); }

  static String idOf(String name, int size) => 'local:${base64Url.encode(utf8.encode('$name|$size')).replaceAll('=', '')}';

  /// Trả về số file mới thêm và số file không phát được trên thiết bị này.
  Future<({int added, int bad})> pick({bool folder = false}) async { return add(await pickLocal(folder: folder)); }
  Future<({int added, int bad})> add(List<LocalFile> files) async {
    var added = 0, bad = 0;
    busy = true;
    notifyListeners();
    for (final f in files) {
      final id = idOf(f.name, f.size), old = find(id);
      if (old != null) { old.file?.release(); old.file = f; if (old.audio) await _tags(old, f); continue; } // chọn lại file cũ
      final p = await f.probe();
      if (!p.playable) { f.release(); bad++; continue; }
      final x = LocalItem(id: id, name: f.name, size: f.size, added: DateTime.now(), path: f.path, duration: p.duration, thumb: p.thumb, audio: p.audio)..file = f;
      if (x.audio) await _tags(x, f);
      items.insert(0, x);
      added++;
      notifyListeners();
    }
    busy = false;
    _changed();
    return (added: added, bad: bad);
  }

  /// Đọc ngay trên máy, không gửi đi đâu.
  Future<void> _tags(LocalItem x, LocalFile f) async {
    final t = await readTags(f.read, f.size);
    x..name2 = t.title..artist = t.artist..album = t.album;
    if (t.cover != null) x.thumb = await f.shrink(t.cover!) ?? x.thumb;
  }

  Future<VideoDetail> resolve(String id) async {
    final x = find(id), f = x?.file;
    if (x == null) throw ApiError(404, 'file đã bị bỏ khỏi danh sách');
    if (f == null) throw ApiError(410, 'cần chọn lại file này');
    if (!await f.exists()) throw ApiError(410, 'file không còn trên máy');
    return VideoDetail.of({...x._json, 'playback': {'hlsUrl': await f.url()}});
  }

  void progress(String id, double pos) {
    final x = find(id);
    if (x == null) return;
    x.position = pos;
    final d = player.state.duration.inMilliseconds / 1000;
    if (d > 0 && player.isCurrent(id)) x.duration = d;
    _changed();
  }
  void favorite(LocalItem x) { x.favorite = !x.favorite; _changed(); }

  /// Bỏ quyền đọc và mọi thông tin về file. File gốc trên máy không bị đụng tới.
  Future<void> remove(LocalItem x) async {
    if (player.isCurrent(x.id)) await player.close();
    x.file?.release();
    items.remove(x);
    for (final p in playlists.values) { p.remove(x.id); }
    _changed();
  }
  Future<void> clear() async { for (final x in [...items]) { await remove(x); } playlists.clear(); _changed(); }

  void createPlaylist(String name) { playlists.putIfAbsent(name, () => []); _changed(); }
  void removePlaylist(String name) { playlists.remove(name); _changed(); }
  void inPlaylist(String name, String id, bool on) { final p = playlists[name]!; p.remove(id); if (on) p.add(id); _changed(); }
  List<LocalItem> of(String playlist) => [for (final id in playlists[playlist] ?? const <String>[]) ?find(id)];
  int get bytes => items.fold(0, (n, x) => n + (x.thumb?.length ?? 0) + 200);
}
