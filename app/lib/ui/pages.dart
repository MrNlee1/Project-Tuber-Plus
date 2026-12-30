import 'package:flutter/material.dart' hide Thumb;
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import 'free_music.dart';
import '../models.dart';
import '../sync.dart';
import 'account.dart';
import 'watch.dart';
import 'widgets.dart';

List? _categories;
Future<List> categories() async => _categories ??= (await api.get('/categories'))['items'];

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.category});
  final String? category;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late String? cat = widget.category;
  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(height: 52, child: Loader<List>(live: false, load: categories, builder: (_, items, _) => ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
          for (final c in [{'slug': null, 'name': 'Tất cả'}, ...items]) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(c['name']), selected: cat == c['slug'], onSelected: (_) => setState(() => cat = c['slug']))),
        ]))),
        Expanded(child: PagedVideos(
          key: ValueKey(cat),
          header: cat == null ? const _HomeStrips() : null,
          fetch: (l, o) => api.videos('/feed', {'limit': l, 'offset': o, 'category': cat, 'kind': 'video'}),
          youtube: YouTubeSection(key: ValueKey('yt$cat'), path: '/youtube/popular', query: {'category': cat}, autoPages: 3),
          empty: Message(Icons.video_library_outlined, cat == null ? 'Chưa có video nào.\nHãy tải lên video đầu tiên mà bạn có quyền phát hành.' : 'Danh mục này chưa có video.', action: 'Tải video lên', onAction: () => context.push('/upload')),
        )),
      ]);
}

/// Xem tiếp, video mới và khu video ngắn riêng, nằm trên danh sách đề xuất.
class _HomeStrips extends StatelessWidget {
  const _HomeStrips();
  static Future<List<Video>> _quiet(String p, [Map<String, Object?> q = const {}]) async { try { return await api.videos(p, q); } catch (_) { return const []; } }
  @override
  Widget build(BuildContext context) => Loader<List<List<Video>>>(load: () async {
        final r = await Future.wait([api.signedIn ? _quiet('/me/continue') : Future.value(const <Video>[]), _quiet('/feed', {'kind': 'short', 'limit': 12}), _quiet('/youtube/popular', {'kind': 'short'})]);
        return [r[0], [...r[1], ...r[2]].take(16).toList()];
      }, builder: (context, d, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (d[0].isNotEmpty) ...[const _StripTitle('Xem tiếp'), SizedBox(height: 236, child: ListView.separated(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24), itemCount: d[0].length, separatorBuilder: (_, _) => const SizedBox(width: 14), itemBuilder: (_, i) => SizedBox(width: 230, child: VideoCard(d[0][i]))))],
        if (d[1].isNotEmpty) ...[
          _StripTitle('Video ngắn', action: 'Xem tất cả', onTap: () => context.go('/shorts')),
          SizedBox(height: 250, child: ListView.separated(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24), itemCount: d[1].length, separatorBuilder: (_, _) => const SizedBox(width: 10), itemBuilder: (_, i) {
            final v = d[1][i];
            return SizedBox(width: 122, child: Semantics(button: true, label: v.title, child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => context.push('/shorts?v=${v.id}', extra: v), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Thumb(v, ratio: 9 / 16), const SizedBox(height: 4),
              Text(v.youtube ? 'YouTube · ${v.title}' : v.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
            ]))));
          })),
        ],
        const FreeMusicStrip(),
      ]));
}

class _StripTitle extends StatelessWidget {
  const _StripTitle(this.text, {this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(24, 14, 16, 8), child: Row(children: [Expanded(child: Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))), if (action != null) TextButton(onPressed: onTap, child: Text(action!))]));
}

/// Danh sách video cá nhân dùng chung một khuôn.
class ListPage extends StatelessWidget {
  const ListPage({super.key, required this.title, required this.path, required this.empty, this.actions = const [], this.trailing, this.header});
  final String title, path, empty;
  final List<Widget> actions;
  final Widget Function(Video, ListOps)? trailing;
  final Widget? header;
  @override
  Widget build(BuildContext context) => NeedLogin(child: PagedVideos(
        header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [PageTitle(title, actions: actions), ?header]),
        fetch: (l, o) => api.videos(path, {'limit': l, 'offset': o}), empty: Message(Icons.inbox_outlined, empty), trailing: trailing));
}

class SubscriptionsPage extends StatelessWidget {
  const SubscriptionsPage({super.key});
  @override
  Widget build(BuildContext context) => ListPage(title: 'Kênh theo dõi', path: '/me/subscriptions/feed', empty: 'Video mới từ kênh bạn theo dõi sẽ hiện ở đây.',
      header: SizedBox(height: 92, child: Loader<List>(load: () async => (await api.get('/me/subscriptions'))['items'], builder: (_, items, _) => ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
        for (final c in items) InkWell(borderRadius: BorderRadius.circular(10), onTap: () => context.push('/channel/${c['id']}'), child: SizedBox(width: 84, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Avatar(c['name'], size: 44), const SizedBox(height: 4), Text(c['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))]))),
      ]))));
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: api, builder: (context, _) {
        final on = api.me?['saveHistory'] != false;
        return ListPage(title: 'Lịch sử xem', path: '/me/history', empty: on ? 'Chưa có lịch sử xem.' : 'Lịch sử đang tạm dừng.',
            header: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(on ? 'Gồm video trong kho và video YouTube xem tại đây. File trên máy không được ghi lên máy chủ.' : 'Lịch sử đang tạm dừng, video bạn xem không được ghi lại.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
            actions: [
              TextButton.icon(onPressed: () => guard(context, () async { await api.patch('/me', {'saveHistory': !on}); await api.loadMe(); }), icon: Icon(on ? Icons.pause : Icons.play_arrow), label: Text(on ? 'Tạm dừng' : 'Ghi tiếp')),
              TextButton.icon(onPressed: () async { if (await confirm(context, 'Xóa toàn bộ lịch sử?', 'Vị trí xem dở và tín hiệu đề xuất từ lịch sử cũng bị xóa. Không thể hoàn tác.', 'Xóa')) Lib.clearHistory(); }, icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Xóa lịch sử')),
            ],
            trailing: (v, ops) => IconButton(tooltip: 'Xóa khỏi lịch sử', icon: const Icon(Icons.close), onPressed: () { Lib.removeHistory(v); ops.drop(); }));
      });
}

class LikesPage extends StatefulWidget {
  const LikesPage({super.key});
  @override
  State<LikesPage> createState() => _LikesPageState();
}

class _LikesPageState extends State<LikesPage> {
  String q = '', sort = 'newest';
  @override
  Widget build(BuildContext context) => NeedLogin(child: Column(children: [
        PageTitle('Video yêu thích', actions: [PlayAllButtons(() => api.videos('/me/likes', {'limit': 50, 'sort': sort, 'q': q}))]),
        Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 4), child: Row(children: [
          Expanded(child: TextField(textInputAction: TextInputAction.search, decoration: const InputDecoration(hintText: 'Tìm trong video yêu thích', prefixIcon: Icon(Icons.search)), onSubmitted: (t) => setState(() => q = t.trim()))),
          const SizedBox(width: 12),
          DropdownButton(value: sort, underline: const SizedBox(), items: const [DropdownMenuItem(value: 'newest', child: Text('Mới thêm')), DropdownMenuItem(value: 'oldest', child: Text('Cũ nhất')), DropdownMenuItem(value: 'title', child: Text('Tên A-Z'))], onChanged: (s) => setState(() => sort = s!)),
        ])),
        Expanded(child: PagedVideos(key: ValueKey('$q|$sort'), fetch: (l, o) => api.videos('/me/likes', {'limit': l, 'offset': o, 'q': q, 'sort': sort}),
            empty: Message(Icons.inbox_outlined, q.isEmpty ? 'Bấm "Yêu thích" ở một video để lưu vào đây.' : 'Không có video yêu thích nào khớp "$q".'),
            trailing: (v, ops) => IconButton(tooltip: 'Bỏ yêu thích', icon: const Icon(Icons.favorite), onPressed: () { Lib.like(v, false); ops.drop(); }))),
      ]));
}

/// Phát tất cả, trộn, hoặc đưa vào hàng đợi. Không đổi danh sách gốc.
class PlayAllButtons extends StatelessWidget {
  const PlayAllButtons(this.load, {super.key});
  final Future<List<Video>> Function() load;
  @override
  Widget build(BuildContext context) {
    Future<void> go(void Function(List<Video>) f) => guard(context, () async { final v = await load(); if (v.isEmpty) { notice('Danh sách trống'); return; } f(v); });
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'Phát tất cả', icon: const Icon(Icons.play_arrow), onPressed: () => go((v) => queue.playAll(v))),
      IconButton(tooltip: 'Trộn', icon: const Icon(Icons.shuffle), onPressed: () => go((v) => queue.playAll(v, shuffled: true))),
      IconButton(tooltip: 'Thêm tất cả vào hàng đợi', icon: const Icon(Icons.queue_music), onPressed: () => go((v) { queue.addAll(v); notice('Đã thêm ${v.length} video vào hàng đợi'); })),
    ]);
  }
}

class UploadsPage extends StatelessWidget {
  const UploadsPage({super.key});
  Future<void> edit(BuildContext context, Video v, VoidCallback reload) async {
    final d = VideoDetail.of(await api.get('/videos/${v.id}'));
    final cats = await categories();
    if (!context.mounted) return;
    final title = TextEditingController(text: d.title), desc = TextEditingController(text: d.description), sub = TextEditingController();
    var vis = d.visibility, cat = d.category;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(title: const Text('Sửa video'), content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'Tiêu đề')),
      TextField(controller: desc, maxLength: 5000, minLines: 2, maxLines: 6, decoration: const InputDecoration(labelText: 'Mô tả')),
      DropdownButtonFormField(isExpanded: true, initialValue: cat, decoration: const InputDecoration(labelText: 'Danh mục'), items: [for (final x in cats) DropdownMenuItem(value: x['slug'] as String, child: Text(x['name']))], onChanged: (x) => cat = x!),
      DropdownButtonFormField(isExpanded: true, initialValue: vis, decoration: const InputDecoration(labelText: 'Hiển thị'), items: const [DropdownMenuItem(value: 'public', child: Text('Công khai')), DropdownMenuItem(value: 'unlisted', child: Text('Không công khai')), DropdownMenuItem(value: 'private', child: Text('Riêng tư'))], onChanged: (x) => vis = x!),
      TextField(controller: sub, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Phụ đề tiếng Việt (dán nội dung SRT hoặc VTT, để trống nếu không đổi)')),
    ]))), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lưu'))])));
    if (ok != true || !context.mounted) return;
    await guard(context, () async {
      await api.patch('/videos/${v.id}', {'title': title.text, 'description': desc.text, 'category': cat, 'visibility': vis});
      if (sub.text.trim().isNotEmpty) await api.put('/videos/${v.id}/subtitles/vi', {'label': 'Tiếng Việt', 'text': sub.text});
    });
    reload();
  }
  @override
  Widget build(BuildContext context) => ListPage(title: 'Video đã tải lên', path: '/me/videos', empty: 'Bạn chưa tải lên video nào.',
      actions: [FilledButton.icon(onPressed: () => context.push('/upload'), icon: const Icon(Icons.upload), label: const Text('Tải lên')), const SizedBox(width: 8), IconButton(tooltip: 'Làm mới', onPressed: () => api.revision.value++, icon: const Icon(Icons.refresh))],
      trailing: (v, ops) => PopupMenuButton<String>(tooltip: 'Tùy chọn', onSelected: (a) async {
        if (a == 'edit') { await guard(context, () => edit(context, v, ops.reload)); }
        else if (await confirm(context, 'Xóa video này?', '"${v.title}" sẽ bị xóa vĩnh viễn cùng bình luận và lượt xem.', 'Xóa') && context.mounted) { if (player.isCurrent(v.id)) await player.close(); if (context.mounted) await guard(context, () => api.delete('/videos/${v.id}')); ops.reload(); }
      }, itemBuilder: (_) => [if (v.status == 'ready') const PopupMenuItem(value: 'edit', child: Text('Sửa')), const PopupMenuItem(value: 'delete', child: Text('Xóa'))]));
}

class PlaylistsPage extends StatelessWidget {
  const PlaylistsPage({super.key});
  @override
  Widget build(BuildContext context) => NeedLogin(child: Loader<List>(load: () async => (await api.get('/me/playlists'))['items'], builder: (context, items, _) => ListView(children: [
        PageTitle('Playlist', actions: [FilledButton.icon(onPressed: () async { final t = await askText(context, 'Playlist mới', label: 'Tên playlist', yes: 'Tạo'); if (t != null && t.trim().isNotEmpty) { Lib.createPlaylist(t.trim()); } }, icon: const Icon(Icons.add), label: const Text('Tạo'))]),
        if (items.isEmpty) const Message(Icons.playlist_add, 'Chưa có playlist nào.'),
        for (final p in items) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.playlist_play), title: Text(p['title']), subtitle: Text('${p['count']} video · ${p['visibility'] == 'public' ? 'Công khai' : 'Riêng tư'}'), onTap: () => context.push('/playlist/${p['id']}')),
      ])));
}

class PlaylistPage extends StatelessWidget {
  const PlaylistPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => Loader<Json>(load: () async => await api.get('/playlists/$id'), builder: (context, p, _) => _Playlist(p, key: ValueKey('$id|${p['version']}|${(p['items'] as List).length}')));
}

class _Playlist extends StatefulWidget {
  const _Playlist(this.p, {super.key});
  final Json p;
  @override
  State<_Playlist> createState() => _PlaylistState();
}

class _PlaylistState extends State<_Playlist> {
  late final p = {...widget.p}, items = [for (final j in p['items']) Video.of(j)];
  String get id => p['id'];
  Future<void> edit() async {
    final title = TextEditingController(text: p['title']), desc = TextEditingController(text: p['description'] ?? '');
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Sửa playlist'), content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: title, maxLength: 100, decoration: const InputDecoration(labelText: 'Tên playlist')), TextField(controller: desc, maxLength: 1000, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Mô tả')),
    ])), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lưu'))]));
    if (ok != true || title.text.trim().isEmpty || !mounted) return;
    setState(() { p['title'] = title.text.trim(); p['description'] = desc.text.trim(); });
    Lib.editPlaylist(id, title: p['title'], description: p['description']);
  }
  void move(int from, int to) {
    final v = items[from];
    setState(() { items.removeAt(from); items.insert(to, v); });
    Lib.movePlaylistItem(id, v, to == 0 ? null : items[to - 1]);
  }
  @override
  Widget build(BuildContext context) {
    final mine = p['isOwner'] == true, public = p['visibility'] == 'public', desc = '${p['description'] ?? ''}';
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: PageTitle(p['title'], actions: [
        PlayAllButtons(() async => items),
        if (mine) ...[
          IconButton(tooltip: 'Sửa tên và mô tả', icon: const Icon(Icons.edit_outlined), onPressed: edit),
          IconButton(tooltip: public ? 'Chuyển thành riêng tư' : 'Công khai playlist', icon: Icon(public ? Icons.public : Icons.lock_outline), onPressed: () { setState(() => p['visibility'] = public ? 'private' : 'public'); Lib.editPlaylist(id, visibility: p['visibility']); }),
          IconButton(tooltip: 'Xóa playlist', icon: const Icon(Icons.delete_outline), onPressed: () async { if (await confirm(context, 'Xóa playlist?', 'Các video trong playlist không bị xóa.', 'Xóa') && context.mounted) { context.canPop() ? context.pop() : context.go('/playlists'); Lib.removePlaylist(id); } }),
        ],
      ])),
      if (desc.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 12), child: Text(desc))),
      if (items.isEmpty) const SliverToBoxAdapter(child: Message(Icons.playlist_play, 'Playlist này chưa có video.')),
      SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), sliver: SliverReorderableList(itemCount: items.length, onReorderItem: move, itemBuilder: (_, i) {
        final v = items[i];
        return Material(key: ValueKey('${v.source}${v.id}'), color: Colors.transparent, child: VideoRow(v, onTap: () => queue.playAll(items, start: i).then((_) { if (context.mounted) context.push(pageOf(v), extra: v); }), trailing: mine ? Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Bỏ khỏi playlist', icon: const Icon(Icons.close), onPressed: () { setState(() => items.removeAt(i)); Lib.inPlaylist(id, v, false); }),
          ReorderableDragStartListener(index: i, child: const Tooltip(message: 'Kéo để đổi thứ tự', child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle)))),
        ]) : null));
      })),
    ]);
  }
}

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});
  @override
  Widget build(BuildContext context) => NeedLogin(child: Loader<(List<Video>, List<Video>)>(load: () async => await (api.videos('/me/continue'), api.videos('/me/likes', {'limit': 12})).wait, builder: (context, d, _) {
        Widget strip(String t, List<Video> v, String empty) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 8), child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              if (v.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(empty)) else SizedBox(height: 250, child: ListView.separated(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24), itemCount: v.length, separatorBuilder: (_, _) => const SizedBox(width: 14), itemBuilder: (_, i) => SizedBox(width: 256, child: VideoCard(v[i])))),
            ]);
        final me = api.me;
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          const SyncStatus(),
          if (me != null) Padding(padding: const EdgeInsets.all(24), child: Row(children: [Avatar(me['name'], size: 64), const SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me['name'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)), Text('@${me['handle']} · ${fmtCount(me['subscriberCount'])} người theo dõi'), TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => context.push('/channel/${me['channelId']}'), child: const Text('Xem kênh của tôi'))]))])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (p, l, i) in const [('/history', 'Lịch sử', Icons.history), ('/playlists', 'Playlist', Icons.playlist_play), ('/likes', 'Yêu thích', Icons.favorite_border), ('/uploads', 'Đã tải lên', Icons.video_library_outlined), ('/queue', 'Hàng đợi', Icons.queue_music), ('/music', 'Nhạc', Icons.music_note_outlined), ('/free-music', 'Nhạc tự do', Icons.library_music_outlined), ('/local', 'File trên máy', Icons.sd_storage_outlined), ('/upload', 'Tải lên', Icons.upload), ('/explore', 'Khám phá', Icons.explore_outlined), ('/settings', 'Cài đặt', Icons.settings_outlined)]) ActionChip(avatar: Icon(i, size: 18), label: Text(l), onPressed: () => context.push(p)),
          ])),
          strip('Xem tiếp', d.$1, 'Video bạn xem dở sẽ hiện ở đây.'),
          strip('Yêu thích gần đây', d.$2, 'Chưa có video yêu thích.'),
        ]);
      }));
}

class ChannelPage extends StatelessWidget {
  const ChannelPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => PagedVideos(
        header: Loader<Json>(load: () async => await api.get('/channels/$id'), builder: (_, j, _) { final c = Channel.of(j); return Padding(padding: const EdgeInsets.all(24), child: Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Avatar(c.name, size: 84),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)), Text('@${c.handle} · ${fmtCount(c.subscribers)} người theo dõi'), if (c.description.isNotEmpty) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Text(c.description, maxLines: 3, overflow: TextOverflow.ellipsis))]),
          FollowButton(c),
        ])); }),
        fetch: (l, o) => api.videos('/channels/$id/videos', {'limit': l, 'offset': o}), empty: const Message(Icons.inbox_outlined, 'Kênh này chưa có video công khai.'));
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) => NeedLogin(child: Loader<List>(live: false, load: () async { final r = await api.get('/me/notifications'); if (r['unread'] > 0) { await api.post('/me/notifications/read'); Future.microtask(() => api.revision.value++); } return r['items']; }, builder: (_, items, _) => ListView(children: [
        const PageTitle('Thông báo'),
        if (items.isEmpty) const Message(Icons.notifications_none, 'Chưa có thông báo.\nBạn sẽ được báo khi kênh đang theo dõi có video mới.'),
        for (final n in items) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: Avatar(n['channelName']), title: Text('${n['channelName']} đã đăng: ${n['title']}'), subtitle: Text(fmtAgo(DateTime.parse(n['createdAt']))), trailing: n['read'] ? null : const Icon(Icons.circle, size: 10), onTap: () => context.push('/watch/${n['videoId']}')),
      ])));
}
