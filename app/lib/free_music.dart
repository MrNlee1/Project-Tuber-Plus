import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'models.dart';

/// Một album nhạc tự do (giấy phép Creative Commons).
class FreeAlbum {
  FreeAlbum.of(Json j)
      : id = j['id'], title = j['title'], artist = j['artist'], cover = j['coverUrl'], license = j['license'] ?? '', licenseUrl = j['licenseUrl'] ?? '', page = j['pageUrl'],
        tracks = [for (final t in j['tracks'] ?? []) Video.of(t)];
  final String id, title, artist, license, licenseUrl, page;
  final String? cover;
  final List<Video> tracks;
}

/// Bài nhạc tự do đã lưu. Chỉ nằm trên thiết bị này.
class FreeMusic extends ChangeNotifier {
  List<Video> saved = [];
  bool has(String id) => saved.any((v) => v.id == id);
  Future<void> load() async {
    try { final s = await api.store.read('freeMusic'); if (s != null) { saved = [for (final j in jsonDecode(s)) Video.of(j)]; notifyListeners(); } } catch (_) {/* dữ liệu cũ hỏng: bắt đầu trống */}
  }
  void toggle(Video v) {
    saved = has(v.id) ? [for (final x in saved) if (x.id != v.id) x] : [v, ...saved];
    notifyListeners();
    api.store.write('freeMusic', jsonEncode([for (final x in saved) x.brief])).ignore();
  }

  static Future<({List<FreeAlbum> items, int? next})> albums({String q = '', String? genre, int page = 1}) async {
    final r = await api.get('/free-music', {'q': q.isEmpty ? null : q, 'genre': genre, 'page': page});
    return (items: [for (final j in r['items']) FreeAlbum.of(j)], next: r['nextPage'] as int?);
  }
  static Future<FreeAlbum> album(String id) async => FreeAlbum.of(await api.get('/free-music/${Uri.encodeComponent(id)}'));
}
