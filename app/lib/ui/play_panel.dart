import 'package:flutter/material.dart' hide Thumb;
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../models.dart';
import '../up_next.dart';
import 'local.dart';
import 'now.dart';
import 'swipe_down.dart';
import 'widgets.dart';

/// Chế độ rạp chiếu phim: khung hình rộng hết trang, phần còn lại nằm dưới. Nhớ cho lần sau trên máy này.
final theater = ValueNotifier(false);
void toggleTheater() { theater.value = !theater.value; api.store.write('theater', theater.value ? 'on' : 'off').ignore(); }
Future<void> loadTheater() async => theater.value = await api.store.read('theater') == 'on';

/// Bố cục trang phát: màn hình rộng là hai cột (khung hình và danh sách phát), hẹp thì khung hình ghim ở trên.
class PlayLayout extends StatefulWidget {
  const PlayLayout({super.key, required this.frame, required this.info, required this.related, this.bar});
  final Widget frame, info, related;

  /// Thanh điều khiển dưới khung hình, chỉ dùng cho YouTube.
  final Widget? bar;
  @override
  State<PlayLayout> createState() => _PlayLayoutState();
}

class _PlayLayoutState extends State<PlayLayout> {
  final _key = GlobalKey(); // đổi bố cục thì dời khung hình, không dựng lại
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: theater, builder: (context, cinema, _) => LayoutBuilder(builder: (context, b) {
        final frame = KeyedSubtree(key: _key, child: widget.frame), bar = widget.bar, info = widget.info, related = widget.related;
        if (b.maxWidth < 1000) {
          final page = Column(children: [
            ConstrainedBox(constraints: BoxConstraints(maxHeight: b.maxHeight * .6), child: SwipeArea(child: frame)),
            if (bar != null) SwipeArea(child: bar),
            Expanded(child: ListView(physics: const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), padding: const EdgeInsets.all(12), children: [info, const SizedBox(height: 16), const MixPanel(maxHeight: 380), related])),
          ]);
          return b.maxWidth < 700 ? SwipeDown(child: page) : page;
        }
        final extra = bar == null ? 0.0 : 76.0, side = (b.maxWidth * .28).clamp(340.0, 440.0);
        if (cinema) {
          final h = (b.maxWidth * 9 / 16).clamp(260.0, (b.maxHeight - extra - 70).clamp(260.0, 2400.0));
          return SingleChildScrollView(child: Column(children: [
            ColoredBox(color: Colors.black, child: SizedBox(width: double.infinity, height: h, child: Center(child: SizedBox(width: h * 16 / 9, height: h, child: frame)))),
            ?bar,
            Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: info), const SizedBox(width: 16),
              SizedBox(width: side, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const MixPanel(maxHeight: 480), related])),
            ])),
          ]));
        }
        // Khung hình không cao quá để tên video và các nút luôn nằm trong màn hình đầu tiên.
        final most = (b.maxHeight - 130 - extra).clamp(260.0, 2000.0), w = (b.maxWidth - side - 48).clamp(0.0, most * 16 / 9);
        return SingleChildScrollView(padding: const EdgeInsets.all(16), child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: w, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ClipRRect(borderRadius: BorderRadius.circular(12), child: Column(children: [frame, ?bar])), const SizedBox(height: 12), info])),
          const SizedBox(width: 16),
          SizedBox(width: side, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [MixPanel(maxHeight: w * 9 / 16 + extra), related])),
        ]));
      }));
}

/// Danh sách đang phát: hàng đợi nếu có, không thì danh sách kết hợp ghép từ video liên quan.
class MixPanel extends StatefulWidget {
  const MixPanel({super.key, required this.maxHeight});
  final double maxHeight;
  @override
  State<MixPanel> createState() => _MixPanelState();
}

class _MixPanelState extends State<MixPanel> {
  bool hidden = false;
  final scroll = ScrollController();
  static const rowHeight = 70.0;
  String? _at;
  @override
  void dispose() { scroll.dispose(); super.dispose(); }

  void _follow(String id, int i) {
    if (_at == id) return;
    _at = id;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && scroll.hasClients) scroll.animateTo((i * rowHeight).clamp(0, scroll.position.maxScrollExtent), duration: const Duration(milliseconds: 250), curve: Curves.easeOut); });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, queue, upNext]), builder: (context, _) {
        final v = player.video, s = Theme.of(context).colorScheme, q = queue.active;
        if (v == null) return const SizedBox.shrink();
        final before = q ? const <Video>[] : upNext.trail, items = q ? [for (final x in queue.items) x.v] : [...before, v, ...upNext.upcoming], on = q ? queue.index : before.length;
        if (items.length < 2 || !q && isShort(v)) return const UpNextRow();
        if (hidden) return Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => hidden = false), icon: const Icon(Icons.playlist_play), label: const Text('Hiện danh sách phát')));
        _follow(v.id, on);
        return Container(
          margin: const EdgeInsets.only(bottom: 16), clipBehavior: Clip.antiAlias, constraints: BoxConstraints(maxHeight: widget.maxHeight < 300 ? 300 : widget.maxHeight),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: s.outlineVariant), color: s.surface),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ColoredBox(color: s.surfaceContainerHigh, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 4, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(q ? 'Hàng đợi' : 'Danh sách kết hợp: ${player.state.title ?? v.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(q ? 'Mục ${on + 1}/${items.length}' : 'Tự ghép từ video liên quan với video đang xem', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: s.onSurfaceVariant)),
                ])),
                IconButton(tooltip: 'Ẩn danh sách phát', onPressed: () => setState(() => hidden = true), icon: const Icon(Icons.close)),
              ]),
              Row(children: [if (q) ...[const RepeatButton(), const ShuffleButton()], const Spacer(), const AutoNextSwitch()]),
            ]))),
            Flexible(child: Scrollbar(controller: scroll, thumbVisibility: true, child: ListView.builder(controller: scroll, shrinkWrap: true, itemExtent: rowHeight, itemCount: items.length, itemBuilder: (context, i) => _Row(items[i], title: i == on ? player.state.title : null, on: i == on, onTap: () => i == on ? null : q ? queue.jump(i) : _open(context, items[i]))))),
            Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: const UpNextRow()),
          ]),
        );
      });
}

/// Mở video khác ngay trên trang phát, không chồng thêm trang.
void _open(BuildContext c, Video v) => c.pushReplacement(pageOf(v), extra: v);

class _Row extends StatelessWidget {
  const _Row(this.v, {this.title, required this.on, required this.onTap});
  final Video v;
  final String? title; // tên thật do trình phát báo về
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Material(color: on ? s.primary.withValues(alpha: .18) : Colors.transparent, child: Semantics(button: true, selected: on, label: '${title ?? v.title}, ${v.channel.name}', child: InkWell(onTap: onTap, child: Row(children: [
      SizedBox(width: 24, child: on ? Icon(Icons.play_arrow, size: 16, color: s.primary) : null),
      SizedBox(width: 100, child: v.kind == 'audio' ? Cover(v.thumb ?? local.find(v.id)?.thumb) : Thumb(v)),
      const SizedBox(width: 8),
      Expanded(child: ExcludeSemantics(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title ?? v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3)),
        Text(v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: s.onSurfaceVariant)),
      ]))),
      SizedBox(width: 32, height: 32, child: VideoMenu(v)),
    ]))));
  }
}

/// Video liên quan dưới danh sách phát, lọc được theo kênh đang xem.
class RelatedList extends StatefulWidget {
  const RelatedList(this.items, {super.key, required this.channel, required this.title, this.empty});
  final List<Video> items;
  final Channel channel;
  final String title;
  final String? empty;
  @override
  State<RelatedList> createState() => _RelatedListState();
}

class _RelatedListState extends State<RelatedList> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final c = widget.channel, same = [for (final v in widget.items) if (c.id.isNotEmpty && v.channel.id == c.id) v], other = [for (final v in widget.items) if (!same.contains(v)) v];
    final show = tab == 1 && same.isNotEmpty ? same : tab == 2 && other.isNotEmpty ? other : widget.items;
    Widget chip(int i, String t) => Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(t), selected: tab == i, showCheckmark: false, onSelected: (_) => setState(() => tab = i)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (same.isNotEmpty && other.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [chip(0, 'Tất cả'), chip(1, 'Của ${c.name}'), chip(2, 'Kênh khác')]))),
      if (widget.items.isEmpty && widget.empty != null) Text(widget.empty!),
      for (final v in show) VideoRow(v, onTap: () => _open(context, v)),
    ]);
  }
}

/// Mở cửa sổ nổi để xem tiếp khi sang tab hoặc ứng dụng khác. Ẩn khi nền tảng không hỗ trợ.
class FloatButton extends StatelessWidget {
  const FloatButton({super.key, this.small = false});
  final bool small;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: player, builder: (context, _) {
        if (!player.canFloat) return const SizedBox.shrink();
        final text = player.engine.floating ? 'Đưa video về trang' : 'Cửa sổ nổi', icon = Icon(player.engine.floating ? Icons.open_in_browser : Icons.picture_in_picture_alt);
        return small ? IconButton(tooltip: text, onPressed: player.toggleFloat, icon: icon) : FilledButton.tonalIcon(onPressed: player.toggleFloat, icon: icon, label: Text(text));
      });
}
