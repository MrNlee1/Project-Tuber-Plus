import 'package:flutter/material.dart' hide Thumb;
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../free_music.dart';
import '../models.dart';
import 'voice_button.dart';
import 'widgets.dart';
import 'youtube.dart' show openYouTube;

const _genres = {'chill': 'Thư giãn', 'piano': 'Piano', 'acoustic': 'Mộc', 'jazz': 'Jazz', 'classical': 'Cổ điển', 'ambient': 'Nhạc nền', 'electronic': 'Điện tử', 'rock': 'Rock', 'folk': 'Dân gian', 'hiphop': 'Hip hop'};
const _about = 'Nghệ sĩ cho phép nghe tự do. Phát tiếp khi khóa màn hình.';

class _Cover extends StatelessWidget {
  const _Cover(this.url, this.size);
  final String? url;
  final double size;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme, none = ColoredBox(color: s.surfaceContainerHigh, child: Icon(Icons.music_note, size: size * .4, color: s.onSurfaceVariant));
    return ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox.square(dimension: size, child: url == null ? none : Image.network(url!, fit: BoxFit.cover, excludeFromSemantics: true, frameBuilder: (_, child, frame, _) => frame == null ? none : child, errorBuilder: (_, _, _) => none)));
  }
}

void _openAlbum(BuildContext c, FreeAlbum a) => c.push('/free-music/${Uri.encodeComponent(a.id)}');

/// Hàng album cuộn ngang ở trang chủ, trang Nhạc và kết quả tìm nhạc. Kho nhạc không trả lời thì tự ẩn, không chắn phần khác.
class FreeMusicStrip extends StatelessWidget {
  const FreeMusicStrip({super.key, this.q = ''});
  final String q;
  @override
  Widget build(BuildContext context) => Loader<List<FreeAlbum>>(key: ValueKey('free$q'), live: false, load: () async { try { return (await FreeMusic.albums(q: q)).items; } catch (_) { return const []; } }, builder: (context, items, _) => items.isEmpty ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: SourceTitle('Nhạc tự do', _about)), Padding(padding: const EdgeInsets.only(right: 16), child: TextButton(onPressed: () => context.push('/free-music${q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}'}'), child: const Text('Xem tất cả')))]),
        const SizedBox(height: 10),
        SizedBox(height: 178, child: ListView.separated(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24), itemCount: items.length, separatorBuilder: (_, _) => const SizedBox(width: 12), itemBuilder: (_, i) {
          final a = items[i];
          return SizedBox(width: 124, child: Semantics(button: true, label: 'Album ${a.title}, ${a.artist}', child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () => _openAlbum(context, a), child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Cover(a.cover, 124), const SizedBox(height: 6),
            Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            Text(a.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ])))));
        })),
      ]));
}

class FreeMusicPage extends StatefulWidget {
  const FreeMusicPage({super.key, this.q = ''});
  final String q;
  @override
  State<FreeMusicPage> createState() => _FreeMusicPageState();
}

class _FreeMusicPageState extends State<FreeMusicPage> {
  late final text = TextEditingController(text: widget.q);
  late String q = widget.q;
  String? genre;
  final items = <FreeAlbum>[];
  int? next = 1;
  bool loading = false;
  Object? error;
  int gen = 0;
  @override
  void initState() { super.initState(); _more(); }
  @override
  void dispose() { text.dispose(); super.dispose(); }

  void _restart() { gen++; items.clear(); next = 1; loading = false; _more(); }
  void _search(String v) { text.text = v; q = v.trim(); _restart(); }
  Future<void> _more() async {
    if (loading || next == null) return;
    final g = gen;
    setState(() { loading = true; error = null; });
    try {
      final r = await FreeMusic.albums(q: q, genre: genre, page: next!);
      if (g != gen || !mounted) return;
      items.addAll([for (final a in r.items) if (!items.any((x) => x.id == a.id)) a]);
      next = r.next;
    } catch (e) { if (g != gen || !mounted) return; error = e; }
    setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const PageTitle('Nhạc tự do'),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: Text('$_about Nguồn: Internet Archive.')),
        Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 4), child: TextField(controller: text, textInputAction: TextInputAction.search, onSubmitted: _search, decoration: InputDecoration(hintText: 'Tìm album, nghệ sĩ, thể loại', prefixIcon: const Icon(Icons.search), suffixIcon: VoiceButton(_search)))),
        SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), children: [
          for (final (k, l) in [(null, 'Tất cả'), for (final e in _genres.entries) (e.key, e.value)]) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(l), selected: genre == k, onSelected: (_) { genre = k; _restart(); })),
        ])),
        if (q.isEmpty && genre == null) ListenableBuilder(listenable: freeMusic, builder: (_, _) => freeMusic.saved.isEmpty ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SourceTitle('Bài đã lưu', 'Chỉ nằm trên thiết bị này'), for (final v in freeMusic.saved) FreeTrackTile(v, freeMusic.saved), const SourceTitle('Album nghe nhiều', ''),
        ])),
        for (final a in items) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2), leading: _Cover(a.cover, 52), title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis), subtitle: Text('${a.artist} · ${a.license}', maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () => _openAlbum(context, a)),
        if (loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (error != null) Message(Icons.cloud_off_outlined, '$error', action: 'Thử lại', onAction: _more)
        else if (items.isEmpty) Message(Icons.search_off, 'Không có album nào khớp "$q". Kho này chủ yếu là nghệ sĩ độc lập và nhạc quốc tế; hãy thử tên thể loại.')
        else if (next != null) Center(child: Padding(padding: const EdgeInsets.all(12), child: OutlinedButton(onPressed: _more, child: const Text('Xem thêm')))),
      ]);
}

class FreeTrackTile extends StatelessWidget {
  const FreeTrackTile(this.v, this.among, {super.key, this.number});
  final Video v;
  final List<Video> among;
  final int? number;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([freeMusic, player]), builder: (context, _) {
        final now = player.isCurrent(v.id), s = Theme.of(context).colorScheme;
        return ListTile(
          contentPadding: const EdgeInsets.fromLTRB(24, 0, 8, 0), selected: now,
          leading: number == null ? _Cover(v.thumb, 44) : SizedBox(width: 28, child: Center(child: now ? Icon(Icons.graphic_eq, size: 20, color: s.primary) : Text('$number'))),
          title: Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text([v.channel.name, fmtDuration(v.durationS)].where((x) => x.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: VideoMenu(v),
          onTap: () { queue.playAll(among, start: among.indexOf(v)); context.push('/now'); },
        );
      });
}

class FreeAlbumPage extends StatelessWidget {
  const FreeAlbumPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => Loader<FreeAlbum>(live: false, load: () => FreeMusic.album(id), builder: (context, a, _) {
        void play({bool shuffled = false}) { queue.playAll(a.tracks, shuffled: shuffled); context.push('/now'); }
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Cover(a.cover, 112), const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4), Text(a.artist),
              Wrap(children: [
                TextButton(style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)), onPressed: () => openYouTube(a.licenseUrl), child: Text('Giấy phép ${a.license}')),
                TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => openYouTube(a.page), child: const Text('Trang gốc')),
              ]),
            ])),
          ])),
          if (a.tracks.isEmpty) const Message(Icons.music_off_outlined, 'Album này không có file phát được trên điện thoại.')
          else ...[
            Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(onPressed: play, icon: const Icon(Icons.play_arrow), label: const Text('Phát tất cả')),
              OutlinedButton.icon(onPressed: () => play(shuffled: true), icon: const Icon(Icons.shuffle), label: const Text('Trộn bài')),
              OutlinedButton.icon(onPressed: () { queue.addAll(a.tracks); notice('Đã thêm ${a.tracks.length} bài vào hàng đợi'); }, icon: const Icon(Icons.queue_music), label: const Text('Thêm vào hàng đợi')),
            ])),
            const SizedBox(height: 8),
            for (final (i, v) in a.tracks.indexed) FreeTrackTile(v, a.tracks, number: i + 1),
          ],
        ]);
      });
}
