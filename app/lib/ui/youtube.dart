import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models.dart';
import '../player/youtube_engine.dart';

import 'controls.dart';
import 'now.dart';
import 'pages.dart';
import 'play_panel.dart';
import 'stage.dart';
import 'watch.dart';
import 'widgets.dart';

Future<void> openYouTube(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);


class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key, this.q = ''});
  final String q;
  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  late final text = TextEditingController(text: widget.q);
  late String q = widget.q;
  String type = 'video';
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const PageTitle('Khám phá'),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Loader<List>(live: false, load: categories, builder: (_, cs, _) => Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cs) ActionChip(label: Text(c['name']), onPressed: () => context.push('/?category=${c['slug']}'))]))),
        const PageTitle('Tìm trên YouTube'),
        Loader<bool>(live: false, load: () async => (await api.get('/youtube/status'))['enabled'], builder: (_, on, _) => !on
            ? const Message(Icons.key_off_outlined, 'Máy chủ chưa có khóa YouTube Data API.\nThêm YOUTUBE_API_KEY vào cấu hình backend để bật mục này.')
            : Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
                Text('Kết quả lấy từ YouTube Data API. Video phát bằng trình phát chính thức của YouTube và có thể có quảng cáo của YouTube.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                TextField(controller: text, textInputAction: TextInputAction.search, decoration: const InputDecoration(hintText: 'Từ khóa trên YouTube', prefixIcon: Icon(Icons.search)), onSubmitted: (v) => setState(() => q = v.trim())),
                SegmentedButton(segments: const [ButtonSegment(value: 'video', label: Text('Video')), ButtonSegment(value: 'channel', label: Text('Kênh'))], selected: {type}, onSelectionChanged: (s) => setState(() => type = s.first)),
                if (q.isNotEmpty) Loader<List>(key: ValueKey('$type|$q'), live: false, load: () async => (await api.get('/youtube/search', {'q': q, 'type': type}))['items'], builder: (_, items, _) => items.isEmpty ? const Text('Không có kết quả') : Column(children: [
                  for (final j in items) if (type == 'channel') ListTile(leading: j['thumbnailUrl'] == null ? Avatar(j['title']) : ClipOval(child: Image.network(j['thumbnailUrl'], width: 44, height: 44, webHtmlElementStrategy: WebHtmlElementStrategy.fallback)), title: Text(j['title']), trailing: const Icon(Icons.open_in_new), onTap: () => openYouTube(j['url'])) else VideoRow(Video.of(j), width: 200),
                ])),
              ]))),
      ]);
}

class YouTubePage extends StatefulWidget {
  const YouTubePage(this.id, {super.key, this.v});
  final String id;
  final Video? v;
  @override
  State<YouTubePage> createState() => _YouTubePageState();
}

class _YouTubePageState extends State<YouTubePage> {
  String get url => 'https://www.youtube.com/watch?v=${widget.id}';
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) => load()); }
  @override
  void didUpdateWidget(YouTubePage o) { super.didUpdateWidget(o); if (o.id != widget.id) load(); }
  Future<void> load() async {
    final id = widget.id;
    if (!canEmbed || !mounted || player.isCurrent(id) || !RegExp(r'^[\w-]{11}$').hasMatch(id)) return; // đang phát sẵn (từ Mini Player): giữ nguyên phiên
    final d = await resolveVideo(widget.v ?? Video.of({'source': 'youtube', 'id': id, 'title': 'Video YouTube', 'url': url, 'thumbnailUrl': 'https://i.ytimg.com/vi/$id/mqdefault.jpg', 'channel': {'id': '', 'name': 'YouTube'}}));
    if (mounted && id == widget.id) await player.open(d);
  }
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, upNext]), builder: (context, _) {
        final live = player.isCurrent(widget.id), d = live ? player.video : null, v = d ?? widget.v, title = (live ? player.state.title : null) ?? v?.title, s = Theme.of(context).colorScheme;
        return PlayLayout(
          frame: AspectRatio(aspectRatio: 16 / 9, child: !canEmbed ? const Message(Icons.open_in_new, 'Bản Windows mở video YouTube trong trình duyệt hoặc ứng dụng YouTube.')
              : live && player.state.error != null ? Message(Icons.videocam_off_outlined, player.state.error!) : const StageAnchor()),
          bar: live && canEmbed ? const YouTubeBar() : null,
          info: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
            if (title != null) Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
            SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (v != null) Row(mainAxisSize: MainAxisSize.min, children: [Avatar(v.channel.name, size: 40), const SizedBox(width: 10), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(v.channel.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)))]),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (d != null) ...[
                  FilledButton.tonalIcon(onPressed: () => toggleLike(context, d, () => setState(() {})), icon: Icon(d.liked ? Icons.favorite : Icons.favorite_border), label: Text(d.liked ? 'Đã thích' : 'Yêu thích')),
                  FilledButton.tonalIcon(onPressed: () => shareVideo(context, d), icon: const Icon(Icons.link), label: const Text('Chia sẻ')),
                  FilledButton.tonalIcon(onPressed: () => saveToPlaylist(context, d), icon: const Icon(Icons.playlist_add), label: const Text('Lưu')),
                  FilledButton.tonalIcon(onPressed: () { queue.add(d); toast(context, 'Đã thêm vào hàng đợi'); }, icon: const Icon(Icons.queue_music), label: const Text('Hàng đợi')),
                  const FloatButton(),
                  const SleepButton(),
                ],
              ]),
            ])),
            Container(width: double.infinity, padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: s.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              if (v != null && ((v.views ?? 0) > 0 || v.publishedAt != null)) Text([if ((v.views ?? 0) > 0) fmtViews(v.views), fmtAgo(v.publishedAt)].where((x) => x.isNotEmpty).join(' · '), style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Trình phát này do YouTube kiểm soát, gồm phụ đề, chất lượng và quảng cáo của YouTube.', style: TextStyle(color: s.onSurfaceVariant)),
              OutlinedButton.icon(onPressed: () => openYouTube(url), icon: const Icon(Icons.open_in_new), label: const Text('Mở trên YouTube')),
            ])),
          ]),
          related: live && upNext.related.isNotEmpty ? RelatedList(upNext.related, key: ValueKey(widget.id), channel: v!.channel, title: 'Liên quan trên YouTube') : const SizedBox.shrink(),
        );
      });
}
