import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../models.dart';
import '../up_next.dart';
import '../player/youtube_engine.dart';
import 'stage.dart';
import 'watch.dart';
import 'widgets.dart';
import 'youtube.dart';

class ShortsPage extends StatefulWidget {
  const ShortsPage({super.key, this.first, this.seed = const []});
  final List<Video> seed;
  final String? first;
  @override
  State<ShortsPage> createState() => _ShortsPageState();
}

class _ShortsPageState extends State<ShortsPage> {
  late final pages = PageController(initialPage: index), focus = FocusNode();
  final ids = <String>[], details = <String, VideoDetail>{};

  /// Video YouTube xếp sau video trong kho. Khóa là mã video.
  final yt = <String, Video>{};
  String? _ytToken;
  bool _ownDone = false;
  bool loading = true, done = false;
  Object? error;
  int index = 0;

  /// Vào trang khi đang xem video khác: video đó phát tiếp ở khung nhỏ, video ngắn chờ người dùng bấm.
  late bool waiting = widget.first == null && widget.seed.isEmpty && player.video != null && player.state.playing;
  void begin() { if (!waiting) return; setState(() => waiting = false); player.setOwner('shorts'); if (ids.isNotEmpty) show(index); }
  @override
  void initState() {
    super.initState();
    player.addListener(_onPlayer);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && !waiting) player.setOwner('shorts'); });
    for (final v in widget.seed) { ids.add(v.id); if (v.youtube) yt[v.id] = v; }
    final first = widget.first;
    if (first != null && !ids.contains(first)) {
      ids.insert(0, first);
      // Mở thẳng địa chỉ: mã 11 ký tự là video YouTube, mã trong kho là UUID.
      if (RegExp(r'^[\w-]{11}$').hasMatch(first)) yt[first] = Video.of({'source': 'youtube', 'id': first, 'kind': 'short', 'title': 'Video ngắn YouTube', 'url': 'https://www.youtube.com/watch?v=$first', 'channel': {'id': '', 'name': 'YouTube'}});
    }
    final playing = player.video; // video đang phát ở nơi khác không chạy tiếp phía sau trang này
    if (!waiting && playing != null && !ids.contains(playing.id)) Future.microtask(() { if (player.isCurrent(playing.id)) player.close(); });
    if (_fixed) { _ownDone = done = true; loading = false; index = ids.indexOf(widget.first ?? ids.first); WidgetsBinding.instance.addPostFrameCallback((_) => show(index)); } else { more(); } // mở từ kết quả tìm: chỉ lướt trong kết quả đó
  }
  @override
  void dispose() { player.removeListener(_onPlayer); pages.dispose(); focus.dispose(); final p = player.video, mine = p != null && ids.contains(p.id); Future.microtask(() { if (mine && player.isCurrent(p.id) && !player.state.playing) player.close(); if (player.owner == 'shorts') player.setOwner(null); }); super.dispose(); }

  bool _armed = false;
  void _onPlayer() {
    if (waiting) return;
    if (index >= ids.length || !player.isCurrent(ids[index])) { _armed = false; return; }
    if (player.state.playing) _armed = true;
    if (_armed && player.state.ended) { _armed = false; _ended(); }
  }

  /// Mỗi video một lần: đưa video ngắn liên quan nhất chưa xem lên ngay sau nó. Trả về false nếu không có.
  final _related = <String, Future<bool>>{};
  bool get _fixed => widget.seed.length > 1; // mở từ kết quả tìm: giữ đúng danh sách đó
  Future<bool> _relate(String id) => _related[id] ??= () async {
    if (_fixed) return ids.indexOf(id) + 1 < ids.length;
    try {
      final r = yt.containsKey(id) ? await ytRelated.after(id) : await relatedInLibrary(id);
      if (!mounted) return false;
      final at = ids.indexOf(id), before = ids.sublist(0, at + 1), next = r.where((v) => !before.contains(v.id)).firstOrNull;
      if (next == null) return false;
      if (index > at) return true; // đã vuốt sang video khác, không đổi thứ tự nữa
      setState(() { ids..remove(next.id)..insert(at + 1, next.id); if (next.youtube) yt[next.id] = next; });
      return true;
    } catch (_) { _related.remove(id); return false; }
  }();
  Future<void> _ended() async {
    if (player.takeSleepAtEnd() || !autoNext.value || typing) return;
    final id = ids[index];
    if (await _relate(id) && mounted && ids[index] == id) step(1);
  }

  int _offset = 0;
  Future<void> more() async {
    setState(() { loading = true; error = null; });
    try {
      if (!_ownDone) {
        final r = await api.videos('/feed', {'kind': 'short', 'limit': 20, 'offset': _offset});
        _offset += r.length;
        _ownDone = r.length < 20;
        ids.addAll([for (final v in r) if (!ids.contains(v.id)) v.id]);
      }
      if (_ownDone) {
        final r = await api.get('/youtube/popular', {'kind': 'short', 'pageToken': _ytToken});
        for (final j in r['items']) { final v = Video.of(j); if (!ids.contains(v.id)) { yt[v.id] = v; ids.add(v.id); } }
        _ytToken = r['nextPageToken'];
        done = _ytToken == null;
      }
    } catch (e) { error = e; }
    if (!mounted) return;
    setState(() => loading = false);
    if (ids.isNotEmpty) show(index);
  }

  Future<void> show(int i) async {
    index = i;
    final id = ids[i];
    if (yt.containsKey(id)) {
      setState(() {});
      if (waiting) {} else if (!canEmbed) { player.close(); } else if (!player.isCurrent(id)) { resolveVideo(yt[id]!).then((d) { if (mounted && index == i && ids[i] == id) player.open(d, resume: false); }); }
      _relate(id);
      if (!done && !loading && error == null && i >= ids.length - 3) more();
      return;
    }
    try { details[id] ??= VideoDetail.of(await api.get('/videos/$id')); } catch (e) { if (mounted) toast(context, '$e'); return; }
    if (!mounted || index != i) return;
    setState(() {});
    if (!waiting && !player.isCurrent(id)) await player.open(details[id]!, loop: !autoNext.value, resume: false);
    _relate(id);
    if (!done && !loading && error == null && i >= ids.length - 3) more();
  }

  void step(int d) { final t = index + d; if (t >= 0 && t < ids.length) pages.animateToPage(t, duration: const Duration(milliseconds: 220), curve: Curves.easeOut); }

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return loading ? const Center(child: CircularProgressIndicator()) : error != null ? Message(Icons.cloud_off, '$error', action: 'Thử lại', onAction: more) : Message(Icons.smartphone, 'Chưa có video ngắn nào.\nTải lên một video dọc dài tối đa 3 phút để bắt đầu.', action: 'Tải video lên', onAction: () => context.push('/upload'));
    return Focus(focusNode: focus, autofocus: true, onKeyEvent: (_, e) {
      if (e is KeyUpEvent) return KeyEventResult.ignored;
      if (e.logicalKey == LogicalKeyboardKey.arrowDown) { step(1); } else if (e.logicalKey == LogicalKeyboardKey.arrowUp) { step(-1); } else if (e.logicalKey == LogicalKeyboardKey.space) { waiting ? begin() : player.toggle(); } else if (e.logicalKey == LogicalKeyboardKey.keyM) { player.toggleMute(); } else { return KeyEventResult.ignored; }
      return KeyEventResult.handled;
    }, child: Stack(children: [
      PageView.builder(controller: pages, scrollDirection: Axis.vertical, itemCount: ids.length, onPageChanged: (i) { error = null; show(i); }, // lỗi tải thêm được thử lại ở lần chuyển video sau
        itemBuilder: (_, i) => yt[ids[i]] != null ? _YouTubeShort(yt[ids[i]]!, key: ValueKey(ids[i]), active: i == index, step: step, onStart: waiting ? begin : null) : _Short(details[ids[i]], active: i == index, onStart: waiting ? begin : null)),
      if (MediaQuery.sizeOf(context).width >= 700) Positioned(right: 24, top: 0, bottom: 0, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton.filledTonal(tooltip: 'Video trước', onPressed: () => step(-1), icon: const Icon(Icons.arrow_upward)), const SizedBox(height: 12), IconButton.filledTonal(tooltip: 'Video tiếp theo', onPressed: () => step(1), icon: const Icon(Icons.arrow_downward)),
      ])),
      if (MediaQuery.sizeOf(context).width >= 700 || yt[ids[index]] == null) Positioned(left: 12, top: 12, child: IconButton.filledTonal(tooltip: 'Tìm video ngắn', onPressed: () => context.push('/shorts/search'), icon: const Icon(Icons.search))),
    ]));
  }
}

class _Short extends StatefulWidget {
  const _Short(this.v, {required this.active, this.onStart});
  final VoidCallback? onStart;
  final VideoDetail? v;
  final bool active;
  @override
  State<_Short> createState() => _ShortState();
}

class _ShortState extends State<_Short> {
  @override
  Widget build(BuildContext context) {
    final v = widget.v;
    Widget act(IconData i, String l, VoidCallback f, {String? text}) => Column(children: [IconButton(tooltip: l, onPressed: f, style: IconButton.styleFrom(backgroundColor: Colors.black54), icon: Icon(i, color: Colors.white)), if (text != null) Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)), const SizedBox(height: 8)]);
    return Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: AspectRatio(aspectRatio: 9 / 16, child: ClipRRect(borderRadius: BorderRadius.circular(14), child: ColoredBox(color: Colors.black, child: v == null ? const Center(child: CircularProgressIndicator()) : ListenableBuilder(listenable: player, builder: (context, _) {
      final start = widget.onStart, live = start == null && widget.active && player.isCurrent(v.id) && !player.pip;
      return Stack(fit: StackFit.expand, children: [
        if (live) player.engine.view(BoxFit.cover) else if (v.thumb != null) Image.network(v.thumb!, fit: BoxFit.cover, excludeFromSemantics: true),
        Positioned.fill(child: Semantics(button: true, label: start != null ? 'Phát video ngắn này' : player.state.playing ? 'Tạm dừng' : 'Phát', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: start ?? player.toggle))),
        if (start != null || live && !player.state.playing && !player.state.buffering) const IgnorePointer(child: Center(child: Icon(Icons.play_arrow, size: 72, color: Colors.white70))),
        const Positioned(left: 0, right: 0, bottom: 0, height: 180, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black87, Colors.transparent]))))),
        Positioned(left: 14, right: 70, bottom: 16, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [InkWell(onTap: () => context.push('/channel/${v.channel.id}'), child: Text(v.channel.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))), FollowButton(v.channel)]),
          const SizedBox(height: 6),
          Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
        ])),
        Positioned(right: 8, bottom: 16, child: Column(children: [
          act(v.liked ? Icons.favorite : Icons.favorite_border, 'Yêu thích', () => toggleLike(context, v, () => setState(() {}))),
          act(Icons.comment_outlined, 'Bình luận', () => showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (c) => SizedBox(height: MediaQuery.sizeOf(c).height * .65, child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(c).bottom + 16), child: Comments(v.id))))),
          if (v.share) act(Icons.link, 'Chia sẻ', () => shareVideo(context, v)),
          act(Icons.playlist_add, 'Lưu vào playlist', () => saveToPlaylist(context, v)),
          act(player.muted ? Icons.volume_off : Icons.volume_up, player.muted ? 'Bật tiếng' : 'Tắt tiếng', player.toggleMute),
        ])),
      ]);
    }))))));
  }
}

/// Video ngắn YouTube trong trình phát chính thức. Không đặt gì đè lên trình phát (điều khoản của YouTube),
/// nên tên, nguồn và nút chuyển video nằm ở dải bên dưới; vuốt trên dải đó cũng chuyển video.
class _YouTubeShort extends StatefulWidget {
  const _YouTubeShort(this.v, {super.key, required this.active, required this.step, this.onStart});
  final VoidCallback? onStart;
  final Video v;
  final bool active;
  final void Function(int) step;
  @override
  State<_YouTubeShort> createState() => _YouTubeShortState();
}

class _YouTubeShortState extends State<_YouTubeShort> {
  @override
  Widget build(BuildContext context) {
    final v = widget.v, muted = Theme.of(context).colorScheme.onSurfaceVariant, phone = MediaQuery.sizeOf(context).width < 700;
    final url = v.url ?? 'https://www.youtube.com/watch?v=${v.id}';
    return ListenableBuilder(listenable: player, builder: (context, _) {
    final start = widget.onStart, live = start == null && widget.active && player.isCurrent(v.id), d = live ? player.video : null, failed = live && player.state.error != null;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(children: [
      Expanded(child: Center(child: AspectRatio(aspectRatio: 9 / 16, child: ColoredBox(color: Colors.black, child: live && !failed
          ? const StageAnchor()
          : failed || !canEmbed
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [Text(failed ? 'YouTube không cho phát video này ở đây.' : 'Bản Windows mở video YouTube ở bên ngoài.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)), FilledButton.icon(onPressed: () => openYouTube(url), icon: const Icon(Icons.open_in_new), label: const Text('Mở trên YouTube'))]))
              : Stack(fit: StackFit.expand, children: [
                  if (v.thumb != null) Image.network(v.thumb!, fit: BoxFit.contain, webHtmlElementStrategy: WebHtmlElementStrategy.fallback, errorBuilder: (_, _, _) => const SizedBox(), excludeFromSemantics: true),
                  if (start != null) Center(child: IconButton.filled(tooltip: 'Phát video ngắn này', iconSize: 48, onPressed: start, icon: const Icon(Icons.play_arrow))),
                ]))))),
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: ColoredBox(color: Colors.transparent, child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 4, 0), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${v.channel.name} · YouTube, có thể có quảng cáo', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 12.5)),
        ])),
        IconButton(tooltip: 'Yêu thích', onPressed: d == null ? null : () => toggleLike(context, d, () => setState(() {})), icon: Icon(d?.liked == true ? Icons.favorite : Icons.favorite_border)),
        VideoMenu(v),
        if (phone) IconButton(tooltip: 'Video trước', onPressed: () => widget.step(-1), icon: const Icon(Icons.arrow_upward)),
        if (phone) IconButton(tooltip: 'Video tiếp theo', onPressed: () => widget.step(1), icon: const Icon(Icons.arrow_downward)),
      ])))),
    ]));
    });
  }
}
