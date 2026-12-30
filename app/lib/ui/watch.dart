import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../brand.dart';
import '../models.dart';
import '../sync.dart';
import 'now.dart';
import 'play_panel.dart';
import 'player_box.dart';
import 'widgets.dart';

void shareVideo(BuildContext c, Video v) { Clipboard.setData(ClipboardData(text: v.youtube ? 'https://www.youtube.com/watch?v=${v.id}' : Brand.shareLink(v.id))); toast(c, 'Đã sao chép liên kết'); }

Future<void> toggleLike(BuildContext c, VideoDetail v, VoidCallback done) async {
  if (!requireLogin(c)) return;
  v.liked = !v.liked; // hiện ngay, hàng đồng bộ lo việc gửi kể cả khi mất mạng
  Lib.like(v, v.liked);
  done();
}

class FollowButton extends StatefulWidget {
  const FollowButton(this.channel, {super.key, this.onChanged});
  final Channel channel;
  final VoidCallback? onChanged;
  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  @override
  Widget build(BuildContext context) {
    final c = widget.channel;
    if (c.id == api.me?['channelId']) return const SizedBox.shrink();
    Future<void> go() async {
      if (!requireLogin(context)) return;
      final next = !c.subscribed;
      if (await guard(context, () => next ? api.put('/channels/${c.id}/subscription') : api.delete('/channels/${c.id}/subscription')) && mounted) setState(() { c.subscribed = next; c.subscribers += next ? 1 : -1; widget.onChanged?.call(); });
    }
    return c.subscribed ? FilledButton.tonal(onPressed: go, child: const Text('Đang theo dõi')) : FilledButton(onPressed: go, child: const Text('Theo dõi'));
  }
}

Future<void> saveToPlaylist(BuildContext context, Video v) async {
  if (!requireLogin(context)) return;
  final changed = <String, bool>{}, fresh = <(String, String)>[];
  await showDialog<void>(context: context, builder: (c) => AlertDialog(title: const Text('Lưu vào playlist'), content: SizedBox(width: 360, child: Loader<List>(live: false, load: () async => (await api.get('/me/playlists'))['items'], builder: (c, items, _) => StatefulBuilder(builder: (c, set) => SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
    for (final (id, title) in fresh) CheckboxListTile(value: changed[id], title: Text(title), onChanged: (on) => set(() { changed[id] = on!; Lib.inPlaylist(id, v, on); })),
    for (final p in items) CheckboxListTile(value: changed[p['id']] ?? (p['videoIds'] as List).contains(v.id), title: Text(p['title']), onChanged: (on) => set(() { changed[p['id']] = on!; Lib.inPlaylist(p['id'], v, on); })),
    ListTile(leading: const Icon(Icons.add), title: const Text('Tạo playlist mới'), onTap: () async { final t = await askText(c, 'Playlist mới', label: 'Tên playlist', yes: 'Tạo'); if (t == null || t.trim().isEmpty || !c.mounted) return; set(() { final id = Lib.createPlaylist(t.trim()); Lib.inPlaylist(id, v, true); changed[id] = true; fresh.add((id, t.trim())); }); }),
  ]))))), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Xong'))]));
}

Future<void> reportVideo(BuildContext context, String id) async {
  const reasons = {'copyright': 'Vi phạm bản quyền', 'illegal': 'Nội dung trái pháp luật', 'spam': 'Spam hoặc lừa đảo', 'other': 'Lý do khác'};
  final r = await showDialog<String>(context: context, builder: (c) => SimpleDialog(title: const Text('Báo cáo video'), children: [for (final e in reasons.entries) SimpleDialogOption(onPressed: () => Navigator.pop(c, e.key), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(e.value)))]));
  if (r != null && context.mounted && await guard(context, () => api.post('/videos/$id/report', {'reason': r})) && context.mounted) toast(context, 'Đã gửi báo cáo');
}

class WatchPage extends StatefulWidget {
  const WatchPage(this.id, {super.key});
  final String id;
  @override
  State<WatchPage> createState() => _WatchPageState();
}

class _WatchPageState extends State<WatchPage> {
  VideoDetail? v;
  Object? error;
  @override
  void initState() { super.initState(); load(); }
  @override
  void didUpdateWidget(WatchPage o) { super.didUpdateWidget(o); if (o.id != widget.id) { setState(() { v = null; error = null; }); load(); } }
  Future<void> load() async {
    final id = widget.id;
    try {
      final d = VideoDetail.of(await api.get('/videos/$id'));
      if (!mounted || id != widget.id) return;
      setState(() => v = d);
      await player.open(d);
    } catch (e) { if (mounted) setState(() => error = e); }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return Message(Icons.videocam_off_outlined, '$error', action: 'Thử lại', onAction: () { setState(() => error = null); load(); });
    final d = v;
    final frame = AspectRatio(aspectRatio: 16 / 9, child: ListenableBuilder(listenable: player, builder: (_, _) => player.isCurrent(widget.id) && !player.fullscreen && !player.pip ? const PlayerBox() : ColoredBox(color: Colors.black, child: d == null || player.isCurrent(widget.id) ? null : Center(child: IconButton(tooltip: 'Phát video này', iconSize: 64, color: Colors.white, onPressed: () => player.open(d), icon: const Icon(Icons.play_circle_outline))))));
    return PlayLayout(frame: frame,
      info: d == null ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())) : _Info(d),
      related: d == null ? const SizedBox.shrink() : Loader<List<Video>>(key: ValueKey('r${widget.id}'), live: false, load: () => api.videos('/videos/${widget.id}/related', {'limit': 15}), builder: (_, items, _) => RelatedList(items, channel: d.channel, title: 'Video liên quan', empty: 'Chưa có video liên quan')));
  }
}

class _Info extends StatefulWidget {
  const _Info(this.v);
  final VideoDetail v;
  @override
  State<_Info> createState() => _InfoState();
}

class _InfoState extends State<_Info> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final v = widget.v, s = Theme.of(context).colorScheme;
    const rights = {'own': 'Người đăng xác nhận tự sở hữu', 'licensed': 'Được cấp phép', 'cc': 'Creative Commons', 'public_domain': 'Phạm vi công cộng'};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SelectableText(v.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3)),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        InkWell(borderRadius: BorderRadius.circular(8), onTap: () => context.push('/channel/${v.channel.id}'), child: Row(mainAxisSize: MainAxisSize.min, children: [
          Avatar(v.channel.name, size: 40), const SizedBox(width: 10),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(v.channel.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)), Text('${fmtCount(v.channel.subscribers)} người theo dõi', style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant))])),
        ])),
        FollowButton(v.channel, onChanged: () => setState(() {})),
        FilledButton.tonalIcon(onPressed: () => toggleLike(context, v, () => setState(() {})), icon: Icon(v.liked ? Icons.favorite : Icons.favorite_border), label: Text(v.liked ? 'Đã thích' : 'Yêu thích')),
        FilledButton.tonalIcon(onPressed: () => saveToPlaylist(context, v), icon: const Icon(Icons.playlist_add), label: const Text('Lưu')),
        if (v.share) FilledButton.tonalIcon(onPressed: () => shareVideo(context, v), icon: const Icon(Icons.link), label: const Text('Chia sẻ')),
        FilledButton.tonalIcon(onPressed: () { queue.add(v); toast(context, 'Đã thêm vào hàng đợi'); }, icon: const Icon(Icons.queue_music), label: const Text('Hàng đợi')),
        const FloatButton(),
        const SleepButton(),
        IconButton(tooltip: 'Báo cáo', onPressed: () => reportVideo(context, v.id), icon: const Icon(Icons.flag_outlined)),
      ]),
      const SizedBox(height: 14),
      Material(color: s.surfaceContainerHigh, borderRadius: BorderRadius.circular(12), child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => setState(() => open = !open), child: Padding(padding: const EdgeInsets.all(14), child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${fmtViews(v.views)} · ${fmtAgo(v.publishedAt)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Text(v.description.isEmpty ? 'Không có mô tả.' : v.description, maxLines: open ? null : 2, overflow: open ? null : TextOverflow.ellipsis),
        if (open) ...[
          if (v.tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 6, children: [for (final t in v.tags) ActionChip(label: Text('#$t'), onPressed: () => context.push('/search?q=${Uri.encodeQueryComponent(t)}'))])),
          Padding(padding: const EdgeInsets.only(top: 10), child: Text('Bản quyền: ${rights[v.rights] ?? v.rights}${v.rightsNote.isEmpty ? '' : ' · ${v.rightsNote}'}', style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant))),
        ],
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(open ? 'Thu gọn' : 'Xem thêm', style: const TextStyle(fontWeight: FontWeight.w600))),
      ]))))),
      const SizedBox(height: 20),
      Comments(v.id),
    ]);
  }
}

class Comments extends StatefulWidget {
  const Comments(this.videoId, {super.key});
  final String videoId;
  @override
  State<Comments> createState() => _CommentsState();
}

class _CommentsState extends State<Comments> {
  final text = TextEditingController();
  @override
  Widget build(BuildContext context) => Loader<List>(key: ValueKey(widget.videoId), live: false, load: () async => (await api.get('/videos/${widget.videoId}/comments', {'limit': 50}))['items'], builder: (context, items, reload) {
        Future<void> send() async {
          if (!requireLogin(context) || text.text.trim().isEmpty) return;
          if (await guard(context, () => api.post('/videos/${widget.videoId}/comments', {'body': text.text.trim()}))) { text.clear(); reload(); }
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${items.length}${items.length == 50 ? '+' : ''} bình luận', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(controller: text, maxLength: 2000, minLines: 1, maxLines: 5, decoration: InputDecoration(hintText: 'Viết bình luận', counterText: '', suffixIcon: IconButton(tooltip: 'Gửi bình luận', onPressed: send, icon: const Icon(Icons.send)))),
          const SizedBox(height: 8),
          for (final c in items) ListTile(contentPadding: EdgeInsets.zero, leading: Avatar(c['author']), title: Text('${c['author']} · ${fmtAgo(DateTime.parse(c['createdAt']))}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)), subtitle: Text(c['body'], style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
              trailing: c['mine'] == true ? IconButton(tooltip: 'Xóa bình luận', icon: const Icon(Icons.delete_outline), onPressed: () async { await guard(context, () => api.delete('/comments/${c['id']}')); reload(); }) : null),
        ]);
      });
}
