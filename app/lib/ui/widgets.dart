import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../api.dart';
import '../app_state.dart';
import '../models.dart';
import '../sync.dart';
import '../up_next.dart';
import 'watch.dart';
import 'youtube.dart';

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(m)));

/// Chạy hành động và báo lỗi cho người dùng thay vì nuốt lỗi.
Future<bool> guard(BuildContext c, Future<void> Function() f) async {
  try { await f(); return true; } catch (e) { if (c.mounted) toast(c, '$e'); return false; }
}

bool requireLogin(BuildContext c) {
  if (api.signedIn) return true;
  c.push('/login');
  return false;
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 36});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final hue = name.codeUnits.fold(0, (a, b) => (a * 31 + b) % 360).toDouble();
    return Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: HSLColor.fromAHSL(1, hue, .45, .32).toColor()),
        child: ExcludeSemantics(child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .45))));
  }
}

class Thumb extends StatelessWidget {
  const Thumb(this.v, {super.key, this.ratio = 16 / 9});
  final Video v;
  final double ratio;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final empty = ColoredBox(color: s.surfaceContainerHigh, child: Center(child: Icon(v.status == 'failed' ? Icons.error_outline : v.status == 'processing' ? Icons.hourglass_top : Icons.movie_outlined, color: s.onSurfaceVariant)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(aspectRatio: ratio, child: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: Colors.black, child: v.thumb == null ? empty : Image.network(v.thumb!, fit: v.kind == 'short' && ratio > 1 ? BoxFit.contain : BoxFit.cover, webHtmlElementStrategy: WebHtmlElementStrategy.fallback, errorBuilder: (_, _, _) => empty, excludeFromSemantics: true)),
        if (v.durationS != null) Positioned(right: 6, bottom: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), decoration: BoxDecoration(color: Colors.black.withValues(alpha: .82), borderRadius: BorderRadius.circular(5)), child: Text(fmtDuration(v.durationS), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)))),
        if (v.positionS > 0 && (v.durationS ?? 0) > 0) Align(alignment: Alignment.bottomCenter, child: LinearProgressIndicator(value: (v.positionS / v.durationS!).clamp(0, 1), minHeight: 3, backgroundColor: Colors.white24)),
      ])),
    );
  }
}

String metaLine(Video v) => [
      if (v.status == 'processing') 'Đang xử lý' else if (v.status == 'failed') (v.error ?? 'Xử lý thất bại') else fmtViews(v.views),
      if (v.visibility == 'private') 'Riêng tư' else if (v.visibility == 'unlisted') 'Không công khai',
      fmtAgo(v.publishedAt),
      if (v.completed) 'Đã xem xong',
      if (v.json['kindKnown'] == false) 'Chưa xác định là video ngắn hay thường',
    ].where((x) => x.isNotEmpty).join(' · ');

/// Thao tác chung của một video ở mọi danh sách. Chỉ hiện việc được phép với nguồn đó.
class VideoMenu extends StatelessWidget {
  const VideoMenu(this.v, {super.key});
  final Video v;
  @override
  Widget build(BuildContext context) => PopupMenuButton<void>(tooltip: 'Tùy chọn khác', icon: const Icon(Icons.more_vert, size: 20), padding: EdgeInsets.zero, itemBuilder: (_) => [
        PopupMenuItem(onTap: () { queue.playNext(v); toast(context, 'Sẽ phát tiếp theo'); }, child: const Text('Phát tiếp theo')),
        PopupMenuItem(onTap: () { queue.add(v); toast(context, 'Đã thêm vào hàng đợi'); }, child: const Text('Thêm vào hàng đợi')),
        if (v.syncs) PopupMenuItem(onTap: () => saveToPlaylist(context, v), child: const Text('Lưu vào playlist')),
        if (v.syncs) PopupMenuItem(onTap: () { if (requireLogin(context)) { Lib.like(v, true); toast(context, 'Đã thêm vào yêu thích'); } }, child: const Text('Thêm vào yêu thích')),
        if (v.free) PopupMenuItem(onTap: () => freeMusic.toggle(v), child: Text(freeMusic.has(v.id) ? 'Bỏ lưu bài này' : 'Lưu bài này')),
        if (v.share) PopupMenuItem(onTap: () => shareVideo(context, v), child: const Text('Sao chép liên kết')),
        if (v.youtube) PopupMenuItem(onTap: () => openYouTube(v.url ?? 'https://www.youtube.com/watch?v=${v.id}'), child: const Text('Mở trên YouTube')),
      ]);
}

const _reasons = {'subscribed': 'Từ kênh bạn theo dõi', 'topic': 'Giống chủ đề bạn hay xem', 'category': 'Danh mục bạn quan tâm'};

void openVideo(BuildContext c, Video v) {
  if (!v.syncs) { queue.playNow(v); c.push('/now'); return; }
  if (v.youtube) { c.push(v.kind == 'short' ? '/shorts?v=${v.id}' : '/youtube/${v.id}', extra: v); return; }
  if (v.status != 'ready') { toast(c, v.status == 'failed' ? 'Video này xử lý thất bại' : 'Video đang được xử lý'); return; }
  c.push(v.kind == 'short' ? '/shorts?v=${v.id}' : '/watch/${v.id}');
}

class VideoCard extends StatelessWidget {
  const VideoCard(this.v, {super.key, this.trailing, this.onTap});
  final VoidCallback? onTap;
  final Video v;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), muted = t.colorScheme.onSurfaceVariant;
    return Semantics(button: true, label: '${v.title}, ${v.channel.name}', child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap ?? () => openVideo(context, v),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Thumb(v),
        Padding(padding: const EdgeInsets.fromLTRB(4, 10, 0, 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(v.channel.name),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 3),
            Text(v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 13)),
            Text(metaLine(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 13)),
            if (_reasons[v.reason] != null) Text(_reasons[v.reason]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: t.colorScheme.primary, fontSize: 12)),
          ])),
          SizedBox(width: 32, height: 32, child: VideoMenu(v)),
          ?trailing,
        ])),
      ]),
    ));
  }
}

class VideoRow extends StatelessWidget {
  const VideoRow(this.v, {super.key, this.width = 168, this.trailing, this.onTap});
  final VoidCallback? onTap;
  final Video v;
  final double width;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    return InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap ?? () => openVideo(context, v), child: Padding(padding: const EdgeInsets.all(4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: width, child: Thumb(v)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)),
        const SizedBox(height: 4),
        Text(v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
        Text(metaLine(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
      ])),
      SizedBox(width: 32, height: 32, child: VideoMenu(v)),
      ?trailing,
    ])));
  }
}

class Message extends StatelessWidget {
  const Message(this.icon, this.text, {super.key, this.action, this.onAction});
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 44, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.45)),
        if (action != null) ...[const SizedBox(height: 16), FilledButton(onPressed: onAction, child: Text(action!))],
      ])));
}

/// Tải dữ liệu với đủ trạng thái đang tải / lỗi / có dữ liệu; tự tải lại khi thư viện thay đổi.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.live = true});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  final bool live;
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? data;
  Object? error;
  int gen = 0;
  @override
  void initState() { super.initState(); if (widget.live) api.revision.addListener(run); run(); }
  @override
  void dispose() { api.revision.removeListener(run); super.dispose(); }
  Future<void> run() async {
    final g = ++gen;
    try { final d = await widget.load(); if (mounted && g == gen) setState(() { data = d; error = null; }); }
    catch (e) { if (mounted && g == gen) setState(() => error = e); }
  }
  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d != null) return widget.builder(context, d, run);
    if (error != null) return Message(Icons.cloud_off, '$error', action: 'Thử lại', onAction: () { setState(() => error = null); run(); });
    return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
  }
}

/// Hành động của danh sách cho nút ở từng video.
typedef ListOps = ({VoidCallback reload, VoidCallback drop});
typedef PageFetch = Future<List<Video>> Function(int limit, int offset);

/// Lưới co giãn. Tự tải thêm tối đa 3 trang liên tiếp, sau đó chờ người dùng bấm "Xem thêm".
class PagedVideos extends StatefulWidget {
  const PagedVideos({super.key, required this.fetch, required this.empty, this.header, this.trailing, this.youtube, this.onTap});
  final PageFetch fetch;
  final void Function(Video, List<Video>)? onTap;

  /// Mục YouTube nằm dưới kho của ứng dụng, luôn tách riêng và ghi rõ nguồn.
  final YouTubeSection? youtube;
  final Widget empty;
  final Widget? header;
  final Widget Function(Video, ListOps)? trailing;
  @override
  State<PagedVideos> createState() => _PagedVideosState();
}

class _PagedVideosState extends State<PagedVideos> {
  int get size => widget.youtube == null ? 24 : 12;
  final items = <Video>[];
  bool loading = false, done = false, open = false;
  Object? error;
  int auto = 0, gen = 0;
  @override
  void initState() { super.initState(); api.revision.addListener(reload); more(); }
  @override
  void dispose() { api.revision.removeListener(reload); super.dispose(); }

  Future<void> reload() => _load(reset: true);
  Future<void> more() async { if (!loading && !done) await _load(); }
  Future<void> _load({bool reset = false}) async {
    final g = ++gen;
    setState(() { loading = true; error = null; });
    try {
      final r = await widget.fetch(size, reset ? 0 : items.length);
      if (!mounted || g != gen) return;
      setState(() {
        if (reset) { items.clear(); auto = 0; }
        final have = {for (final i in items) i.id};
        items.addAll(r.where((v) => have.add(v.id)));
        done = r.length < size;
      });
    } catch (e) { if (mounted && g == gen) setState(() => error = e); }
    finally { if (mounted && g == gen) setState(() => loading = false); }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final phone = box.maxWidth < 560, pad = phone ? 12.0 : 24.0;
        final cols = phone ? 1 : (box.maxWidth / 320).floor().clamp(2, 6);
        final w = (box.maxWidth - pad * 2 - (cols - 1) * 16) / cols;
        // Có mục YouTube: kho chỉ chiếm một hàng cho tới khi bấm "Xem thêm".
        final short = widget.youtube != null && !open && items.length > (cols < 2 ? 2 : cols), shown = short ? (cols < 2 ? 2 : cols) : items.length;
        return RefreshIndicator(
          onRefresh: reload,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) { if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 600 && auto < 2 && widget.youtube == null && !loading && !done && error == null) { auto++; more(); } return false; },
            child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
              if (widget.header != null) SliverToBoxAdapter(child: widget.header),
              if (widget.youtube != null) const SliverToBoxAdapter(child: SourceTitle('Kho TuBer Plus', 'Không có quảng cáo')),
              if (items.isEmpty && widget.youtube != null) SliverToBoxAdapter(child: loading ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())) : error != null ? Message(Icons.cloud_off, '$error', action: 'Thử lại', onAction: reload) : Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 12), child: Text('Kho chưa có video phù hợp.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))))
              else if (items.isEmpty) SliverFillRemaining(hasScrollBody: false, child: loading ? const Center(child: CircularProgressIndicator()) : error != null ? Message(Icons.cloud_off, '$error', action: 'Thử lại', onAction: reload) : widget.empty),
              SliverPadding(padding: EdgeInsets.fromLTRB(pad, 12, pad, 0), sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, crossAxisSpacing: 16, mainAxisSpacing: 18, mainAxisExtent: w * 9 / 16 + 112),
                itemCount: shown,
                itemBuilder: (_, i) => VideoCard(items[i], key: ValueKey(items[i].id), onTap: widget.onTap == null ? null : () => widget.onTap!(items[i], items), trailing: widget.trailing?.call(items[i], (reload: reload, drop: () => setState(() => items.removeAt(i))))),
              )),
              if (items.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: widget.youtube == null ? const EdgeInsets.all(24) : const EdgeInsets.symmetric(vertical: 4), child: Center(child: short ? TextButton(onPressed: () => setState(() => open = true), child: const Text('Xem thêm trong kho')) : loading ? const CircularProgressIndicator() : done ? null : OutlinedButton(onPressed: () { auto = 0; more(); }, child: Text(error != null ? 'Thử lại' : 'Xem thêm'))))),
              ?widget.youtube,
            ]),
          ),
        );
      });
}

class AutoNextSwitch extends StatelessWidget {
  const AutoNextSwitch({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: autoNext, builder: (_, on, _) => MergeSemantics(child: InkWell(borderRadius: BorderRadius.circular(8), onTap: () => setAutoNext(!on), child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.only(left: 8), child: Text('Tự chuyển tiếp', style: TextStyle(fontSize: 13))), Switch(value: on, onChanged: setAutoNext),
      ]))));
}

class SourceTitle extends StatelessWidget {
  const SourceTitle(this.text, this.note, {super.key});
  final String text, note;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)), Text(note, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
      ]));
}

/// Video YouTube hợp lệ (máy chủ đã lọc), lấy qua API chính thức. Là sliver, tự tải khi cuộn tới gần cuối tối đa [autoPages] trang.
class YouTubeSection extends StatefulWidget {
  const YouTubeSection({super.key, required this.path, this.query = const {}, this.autoPages = 0, this.onTap});
  final void Function(Video, List<Video>)? onTap;
  final String path;
  final Map<String, Object?> query;
  final int autoPages;
  @override
  State<YouTubeSection> createState() => _YouTubeSectionState();
}

class _YouTubeSectionState extends State<YouTubeSection> {
  final items = <Video>[];
  String? token;
  bool loading = false, done = false, off = false;
  int unverified = 0;
  Object? error;
  int auto = 0;
  @override
  void initState() { super.initState(); more(); }

  Future<void> more() async {
    if (loading || done) return;
    setState(() { loading = true; error = null; });
    try {
      final r = await api.get(widget.path, {...widget.query, 'pageToken': token});
      if (!mounted) return;
      final have = {for (final i in items) i.id};
      items.addAll([for (final j in r['items']) Video.of(j)].where((v) => have.add(v.id)));
      token = r['nextPageToken'];
      done = token == null;
      off = r['enabled'] == false;
      unverified += (r['unverified'] as int?) ?? 0;
    } on ApiError catch (e) { if (e.message.startsWith('Chưa cấu hình')) { off = done = true; } else { error = e; } }
    catch (e) { error = e; }
    if (mounted) setState(() => loading = false);
  }

  Widget _unknown(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 0), child: Text('$unverified video chưa xác định được có phải video ngắn hay không nên không hiện ở đây.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));

  @override
  Widget build(BuildContext context) {
    if (off || done && items.isEmpty) return SliverToBoxAdapter(child: unverified > 0 ? _unknown(context) : null);
    return SliverLayoutBuilder(builder: (context, c) {
      final width = c.crossAxisExtent, phone = width < 560, pad = phone ? 12.0 : 24.0, cols = phone ? 1 : (width / 320).floor().clamp(2, 6), w = (width - pad * 2 - (cols - 1) * 16) / cols;
      return SliverMainAxisGroup(slivers: [
        const SliverToBoxAdapter(child: SourceTitle('YouTube', 'Xem ngay tại đây bằng trình phát chính thức, có thể có quảng cáo của YouTube')),
        SliverPadding(padding: EdgeInsets.fromLTRB(pad, 12, pad, 0), sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, crossAxisSpacing: 16, mainAxisSpacing: 18, mainAxisExtent: w * 9 / 16 + 112),
          itemCount: items.length,
          itemBuilder: (_, i) {
            if (i == items.length - 1 && auto < widget.autoPages && !loading && !done && error == null) { auto++; WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) more(); }); }
            return VideoCard(items[i], key: ValueKey(items[i].id), onTap: widget.onTap == null ? null : () => widget.onTap!(items[i], items));
          },
        )),
        if (unverified > 0) SliverToBoxAdapter(child: _unknown(context)),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: Center(child: loading ? const CircularProgressIndicator() : error != null ? Message(Icons.cloud_off, '$error', action: 'Thử lại', onAction: more) : done ? null : OutlinedButton(onPressed: more, child: const Text('Xem thêm từ YouTube'))))),
      ]);
    });
  }
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.actions = const []});
  final String text;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(24, 20, 16, 4), child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8, children: [Text(text, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)), if (actions.isNotEmpty) Row(mainAxisSize: MainAxisSize.min, children: actions)]));
}

class NeedLogin extends StatelessWidget {
  const NeedLogin({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: api, builder: (context, _) => api.signedIn ? child : Message(Icons.lock_outline, 'Đăng nhập để dùng mục này và đồng bộ giữa các thiết bị.', action: 'Đăng nhập', onAction: () => context.push('/login')));
}

Future<bool> confirm(BuildContext c, String title, String body, String yes) async => await showDialog<bool>(context: c, builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [
      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
    ])) ?? false;

Future<String?> askText(BuildContext c, String title, {String label = '', String yes = 'Lưu', bool obscure = false, String initial = ''}) {
  final t = TextEditingController(text: initial);
  return showDialog<String>(context: c, builder: (c) => AlertDialog(title: Text(title), content: TextField(controller: t, autofocus: true, obscureText: obscure, decoration: InputDecoration(labelText: label), onSubmitted: (v) => Navigator.pop(c, v)), actions: [
    TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
    FilledButton(onPressed: () => Navigator.pop(c, t.text), child: Text(yes)),
  ]));
}
