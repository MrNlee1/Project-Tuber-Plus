import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/player/engine.dart';

class MemStore implements KeyStore {
  final m = <String, String>{};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String? v) async => v == null ? m.remove(k) : m[k] = v;
}

class FakeEngine extends Engine {
  final log = <String>[];
  Duration start = Duration.zero;
  @override
  bool loaded = false;
  Duration openDelay = Duration.zero;
  String? session;
  void emit({int pos = 0, int dur = 60, bool playing = true, bool ended = false, String? error, String? from}) => onState?.call(EngineState(session: from, error: error, ended: ended, position: Duration(seconds: pos), duration: Duration(seconds: dur), playing: playing));
  @override
  bool adaptive = false;
  @override
  bool get supportsPip => true;
  @override
  Future<void> open(String url, MediaInfo info, {Duration start = Duration.zero, bool loop = false}) async { if (openDelay > Duration.zero) await Future<void>.delayed(openDelay); log.add('open $url'); this.start = start; loaded = true; session = info.session; }
  @override
  Future<void> play() async { log.add('play'); }
  @override
  Future<void> pause() async { log.add('pause'); }
  @override
  Future<void> seek(Duration p) async { log.add('seek ${p.inSeconds}'); }
  @override
  Future<void> setVolume(double v) async { log.add('vol $v'); }
  @override
  Future<void> setRate(double r) async { log.add('rate $r'); }
  @override
  Future<void> setSubtitle(String? url, String? label, String? lang) async { log.add('sub $lang'); }
  @override
  Future<void> togglePip() async { log.add('pip'); }
  @override
  Future<void> setFullscreen(bool on) async { log.add('fs $on'); }
  @override
  Future<void> close() async { log.add('close'); loaded = false; }
  @override
  Widget view(BoxFit fit) => const SizedBox.expand();
}

Map<String, dynamic> video(int i, {String kind = 'video', double pos = 0}) => {
      'source': 'tuber', 'id': 'v$i', 'title': 'Video số $i có tiêu đề khá dài để kiểm tra việc xuống dòng trên màn hình hẹp', 'category': 'tech', 'tags': ['a'], 'kind': kind, 'status': 'ready', 'visibility': 'public',
      'durationS': 100.0, 'viewCount': i * 1234, 'likeCount': 2, 'publishedAt': '2026-01-01T00:00:00Z', 'thumbnailUrl': null, 'positionS': pos,
      'channel': {'id': 'c1', 'name': 'Kênh Thử Nghiệm Tên Rất Dài', 'handle': 'kenh', 'subscriberCount': 1500, 'subscribed': false},
      'permissions': {'background': true, 'download': false, 'share': true, 'expiresAt': null},
      'description': 'mô tả', 'rightsBasis': 'own', 'liked': false,
      'playback': {'hlsUrl': 'http://x/master', 'renditions': [for (final h in [1080, 720, 360]) {'name': '${h}p', 'height': h, 'url': 'http://x/$h'}], 'subtitles': [{'lang': 'vi', 'label': 'Tiếng Việt', 'url': 'http://x/vi'}]},
    };

bool youtubeOn = false;
Map<String, String> lastSearch = {};

/// Máy chủ giả đủ cho mọi màn hình.
MockClient fakeServer({List<String>? log}) => MockClient((r) async {
      final p = r.url.path;
      log?.add('${r.method} $p');
      if (p == '/search') lastSearch = r.url.queryParameters;
      Object? b;
      if (p == '/auth/login' || p == '/auth/refresh') { b = {'accessToken': 'a2', 'refreshToken': 'r2'}; }
      else if (p == '/me') { b = {'id': 'u', 'email': 'a@b.c', 'name': 'Người Dùng', 'handle': 'nd', 'description': '', 'channelId': 'me', 'subscriberCount': 0, 'personalization': true, 'saveHistory': true, 'interests': ['tech']}; }
      else if (p == '/me/sync') { b = {'results': [for (final o in jsonDecode(r.body)['ops']) {'op': o['op'], 'status': 'applied'}]}; }
      else if (p == '/me/sessions') { b = {'items': [{'id': 's1', 'device': 'Edge trên Windows', 'current': true, 'createdAt': '2026-01-01T00:00:00Z', 'lastUsedAt': '2026-01-01T00:00:00Z'}, {'id': 's2', 'device': 'Chrome trên Android', 'current': false, 'createdAt': '2026-01-01T00:00:00Z', 'lastUsedAt': '2026-01-02T00:00:00Z'}]}; }
      else if (p.startsWith('/me/youtube/')) { b = {'liked': false, 'positionS': 0}; }
      else if (p == '/me/queue') { b = {'queue': null}; }
      else if (p == '/categories') { b = {'items': [{'slug': 'tech', 'name': 'Công nghệ'}, {'slug': 'other', 'name': 'Khác'}]}; }
      else if (p == '/me/subscriptions') { b = {'items': [{'id': 'c1', 'name': 'Kênh', 'handle': 'k'}]}; }
      else if (p == '/me/playlists') { b = {'items': [{'id': 'p1', 'title': 'Xem sau', 'visibility': 'private', 'count': 2, 'videoIds': <String>[]}]}; }
      else if (p == '/me/notifications') { b = {'unread': 1, 'items': [{'channelName': 'Kênh', 'title': 'T', 'createdAt': '2026-01-01T00:00:00Z', 'read': false, 'videoId': 'v1'}]}; }
      else if (p.startsWith('/free-music')) {
        final a = {'id': 'alb', 'title': 'Album tự do', 'artist': 'Nghệ sĩ A', 'coverUrl': null, 'license': 'CC BY 4.0', 'licenseUrl': 'https://creativecommons.org/licenses/by/4.0/', 'pageUrl': 'https://archive.org/details/alb'};
        b = p == '/free-music' ? {'items': [a], 'nextPage': null} : {...a, 'tracks': [for (final i in [1, 2]) {'source': 'free', 'kind': 'audio', 'id': 'alb/$i.mp3', 'title': 'Bài $i', 'durationS': 60, 'url': 'https://archive.org/download/alb/$i.mp3', 'channel': {'id': '', 'name': 'Nghệ sĩ A'}, 'permissions': {'background': true, 'share': false}, 'album': {'id': 'alb', 'title': 'Album tự do', 'license': 'CC BY 4.0'}}]};
      }
      else if (p == '/youtube/related') { b = {'items': [for (final i in ['lq1', 'lq2']) {'source': 'youtube', 'id': i, 'title': 'YT liên quan $i', 'channel': {'id': 'x', 'name': 'Kênh YT'}}]}; }
      else if (p.endsWith('/related')) { final s = p.contains('v9'); b = {'items': [if (!s) video(8), for (final i in s ? [90, 91] : [3, 4, 5, 6]) {...video(i, kind: s ? 'short' : 'video'), 'reason': 'related'}]}; }
      else if (p == '/youtube/status') { b = {'enabled': youtubeOn}; }
      else if (p == '/youtube/popular' && r.url.queryParameters['kind'] == 'short') { b = {'enabled': youtubeOn, 'nextPageToken': null, 'items': [if (youtubeOn) {'source': 'youtube', 'kind': 'video', 'id': 'doc12345678', 'title': 'YT dọc', 'channel': {'id': 'x', 'name': 'Kênh YT'}}]}; }
      else if (p == '/youtube/popular') { b = {'enabled': youtubeOn, 'nextPageToken': null, 'items': [if (youtubeOn) {'source': 'youtube', 'kind': 'video', 'id': 'pop12345678', 'title': 'YT phổ biến', 'channel': {'id': 'x', 'name': 'Kênh YT'}}]}; }
      else if (p == '/youtube/search') { b = {'items': [{'source': 'youtube', 'kind': 'video', 'id': 'abc12345678', 'title': 'YT ${r.url.queryParameters['q']}', 'channel': {'id': 'x', 'name': 'Kênh YT'}}]}; }
      else if (p.endsWith('/comments')) { b = {'items': [{'id': 'm', 'author': 'Bạn', 'body': 'hay', 'createdAt': '2026-01-01T00:00:00Z', 'mine': true}]}; }
      else if (p.endsWith('/play')) { b = {'sessionId': 's1'}; }
      else if (p.endsWith('/progress')) { b = {'counted': false}; }
      else if (p.startsWith('/playlists/')) { b = {'id': 'p1', 'title': 'Xem sau', 'visibility': 'private', 'isOwner': true, 'items': [video(1), video(2)]}; }
      else if (p.startsWith('/channels/') && !p.endsWith('/videos')) { b = {'id': 'c1', 'name': 'Kênh', 'handle': 'k', 'subscriberCount': 3, 'subscribed': false, 'description': 'd'}; }
      else if (RegExp(r'^/videos/v\d+$').hasMatch(p)) { b = video(int.parse(p.split('v').last)); }
      else if (p == '/feed' && r.url.queryParameters['kind'] == 'short') { b = {'items': [video(90, kind: 'short'), video(91, kind: 'short')]}; }
      else { b = {'items': [for (var i = 1; i < 9; i++) video(i, pos: i.toDouble() * 9)], 'channels': [{'id': 'c1', 'name': 'Kênh', 'subscriberCount': 4}]}; }
      return http.Response.bytes(utf8.encode(jsonEncode(b)), 200);
    });
