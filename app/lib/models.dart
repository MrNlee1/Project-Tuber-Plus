import 'player/youtube_engine.dart' show canEmbed;

typedef Json = Map<String, dynamic>;

class Channel {
  Channel(this.id, this.name, {this.handle = '', this.subscribers = 0, this.subscribed = false, this.description = ''});
  factory Channel.of(Json j) => Channel(j['id'], j['name'], handle: j['handle'] ?? '', subscribers: j['subscriberCount'] ?? 0, subscribed: j['subscribed'] ?? false, description: j['description'] ?? '');
  final String id, name, handle, description;
  int subscribers;
  bool subscribed;
}

class Video {
  Video.of(Json j)
      : json = j, id = j['id'], title = j['title'], source = j['source'] ?? 'tuber', kind = j['kind'] ?? 'video', status = j['status'] ?? 'ready',
        visibility = j['visibility'] ?? 'public', category = j['category'] ?? '', tags = [...?(j['tags'] as List?)?.cast<String>()],
        durationS = (j['durationS'] as num?)?.toDouble(), views = (j['viewCount'] as num?)?.toInt(), likes = (j['likeCount'] as num?)?.toInt() ?? 0,
        publishedAt = DateTime.tryParse(j['publishedAt'] ?? j['createdAt'] ?? ''), thumb = j['thumbnailUrl'], url = j['url'], error = j['error'],
        positionS = (j['positionS'] as num?)?.toDouble() ?? 0, reason = j['reason'],
        channel = j['channel'] == null ? Channel('', '') : Channel.of(j['channel']);
  /// Dữ liệu gốc, để lưu lại hoặc dựng [VideoDetail].
  final Json json;

  /// 'tuber' (kho), 'youtube', 'local' (file trên máy) hoặc 'free' (nhạc tự do).
  final String source;
  final String id, title, kind, status, visibility, category;
  bool get youtube => source == 'youtube';
  bool get free => source == 'free';

  /// Lưu được vào tài khoản. File trên máy và nhạc tự do chỉ lưu trên thiết bị.
  bool get syncs => source != 'local' && !free;
  Json? get album => json['album'] as Json?;

  // Không rõ quyền thì coi như không có quyền.
  Json get _perm => (json['permissions'] as Json?) ?? const {};
  bool get background => _perm['background'] == true;
  bool get download => _perm['download'] == true;
  bool get share => source != 'local' && _perm['share'] != false && visibility != 'private';
  bool get completed => json['completed'] == true;

  /// Phần đủ để hiện lại trong hàng đợi; không chứa liên kết phát.
  Json get brief => {'source': source, 'id': id, 'title': title, 'kind': kind, 'durationS': durationS, 'thumbnailUrl': source == 'local' ? null : thumb, 'url': url, 'permissions': json['permissions'], if (album != null) 'album': album, 'channel': {'id': channel.id, 'name': channel.name}};
  final List<String> tags;
  final double? durationS;
  final int? views;
  final int likes;
  final DateTime? publishedAt;
  final String? thumb, url, error, reason;
  double positionS;
  final Channel channel;
}

class Rendition {
  Rendition(this.name, this.height, this.url);
  final String name, url;
  final int height;
}

class Subtitle {
  Subtitle(this.lang, this.label, this.url, {this.origin = 'người đăng'});
  final String lang, label, url;

  /// Ai cung cấp phụ đề: người đăng video hay chính người xem.
  final String origin;
}

class VideoDetail extends Video {
  VideoDetail.of(super.j)
      : description = j['description'] ?? '', liked = j['liked'] ?? false, isOwner = j['isOwner'] ?? false, hlsUrl = j['playback']?['hlsUrl'], audioUrl = j['playback']?['audioUrl'],
        renditions = [for (final r in j['playback']?['renditions'] ?? []) Rendition(r['name'], r['height'], r['url'])],
        subtitles = [for (final s in j['playback']?['subtitles'] ?? []) Subtitle(s['lang'], s['label'], s['url'])],
        rights = j['rightsBasis'] ?? '', rightsNote = j['rightsNote'] ?? '', super.of();
  /// Có thể đưa vào bộ phát trên thiết bị này.
  bool get playable => youtube ? canEmbed : hlsUrl != null;
  final String description, rights, rightsNote;
  final bool isOwner;
  final String? hlsUrl;

  /// File chỉ có tiếng, chỉ có khi nội dung được phép phát nền.
  final String? audioUrl;
  final List<Rendition> renditions;
  final List<Subtitle> subtitles;
  bool liked;
}

String fmtDuration(double? s) {
  if (s == null) return '';
  final t = s.round(), h = t ~/ 3600, m = t % 3600 ~/ 60, x = (t % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$x' : '$m:$x';
}

String fmtCount(int n) {
  String f(double v, String u) => '${v.toStringAsFixed(v < 10 ? 1 : 0).replaceAll('.0', '').replaceAll('.', ',')} $u';
  if (n >= 1000000000) return f(n / 1e9, 'T');
  if (n >= 1000000) return f(n / 1e6, 'Tr');
  if (n >= 1000) return f(n / 1e3, 'N');
  return '$n';
}

String fmtViews(int? n) => n == null ? '' : n == 0 ? 'Chưa có lượt xem' : '${fmtCount(n)} lượt xem';

String fmtAgo(DateTime? t, [DateTime? now]) {
  if (t == null) return '';
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'vừa xong';
  if (d.inHours < 1) return '${d.inMinutes} phút trước';
  if (d.inDays < 1) return '${d.inHours} giờ trước';
  if (d.inDays < 30) return '${d.inDays} ngày trước';
  if (d.inDays < 365) return '${d.inDays ~/ 30} tháng trước';
  return '${d.inDays ~/ 365} năm trước';
}
