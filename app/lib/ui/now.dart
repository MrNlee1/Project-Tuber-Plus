import 'package:flutter/material.dart' hide Thumb;
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import 'free_music.dart';
import '../models.dart';
import '../player/player.dart';
import 'local.dart';
import 'play_panel.dart';
import 'player_box.dart';
import 'stage.dart';
import 'swipe_down.dart';
import 'watch.dart';
import 'widgets.dart';

/// "Tiếp theo: …" kèm nút hủy. Chỉ hủy lần này, không tắt tự chuyển tiếp.
class UpNextRow extends StatelessWidget {
  const UpNextRow({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([upNext, queue]), builder: (context, _) {
        final n = upNext.next, s = Theme.of(context).colorScheme;
        if (player.video == null || n == null && !upNext.cancelled) return const SizedBox.shrink();
        return Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.fromLTRB(12, 2, 4, 2), decoration: BoxDecoration(color: s.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)), child: Row(children: [
          Expanded(child: Text(n == null ? 'Hết video này sẽ dừng' : 'Tiếp theo${queue.hasNext ? ' trong hàng đợi' : ''}: ${n.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
          n == null ? TextButton(onPressed: upNext.uncancel, child: const Text('Phát tiếp')) : IconButton(tooltip: 'Hủy video tiếp theo', iconSize: 18, onPressed: upNext.cancel, icon: const Icon(Icons.close)),
        ]));
      });
}

class SleepButton extends StatelessWidget {
  const SleepButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: player, builder: (context, _) {
        final on = player.sleepAt != null || player.sleepAtEnd, at = player.sleepAt;
        String two(int n) => '$n'.padLeft(2, '0');
        return PopupMenuButton<void>(tooltip: at != null ? 'Hẹn giờ tắt lúc ${two(at.hour)}:${two(at.minute)}' : player.sleepAtEnd ? 'Sẽ dừng khi hết video' : 'Hẹn giờ tắt', icon: Icon(on ? Icons.bedtime : Icons.bedtime_outlined, color: on ? Theme.of(context).colorScheme.primary : null), itemBuilder: (_) => [
          if (on) PopupMenuItem(onTap: () => player.setSleep(null), child: const Text('Bỏ hẹn giờ')),
          for (final m in const [15, 30, 45, 60]) PopupMenuItem(onTap: () => player.setSleep(Duration(minutes: m)), child: Text('$m phút')),
          PopupMenuItem(onTap: () async { final t = await askText(context, 'Hẹn giờ tắt', label: 'Số phút (1 đến 720)', yes: 'Hẹn'); final m = int.tryParse(t?.trim() ?? ''); if (m != null && m >= 1 && m <= 720) { player.setSleep(Duration(minutes: m)); } else if (t != null) { notice('Số phút phải từ 1 đến 720'); } }, child: const Text('Số phút khác')),
          PopupMenuItem(onTap: () => player.setSleep(null, atEnd: true), child: const Text('Khi hết video này')),
        ]);
      });
}

/// Đang phát: dùng cho nhạc, file trên máy và mọi nguồn khác. Chỉ hiển thị lại phiên đang có, không mở phiên mới.
class NowPage extends StatefulWidget {
  const NowPage({super.key});
  @override
  State<NowPage> createState() => _NowPageState();
}

class _NowPageState extends State<NowPage> {
  double? drag;
  Widget _art(VideoDetail v) {
    if (v.youtube) return const AspectRatio(aspectRatio: 16 / 9, child: StageAnchor());
    if (v.kind != 'audio') return AspectRatio(aspectRatio: 16 / 9, child: player.fullscreen || player.pip ? const ColoredBox(color: Colors.black) : const PlayerBox());
    final s = Theme.of(context).colorScheme;
    return AspectRatio(aspectRatio: 1.6, child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.primary, s.surfaceContainerHigh])), child: v.thumb == null ? const Icon(Icons.music_note, size: 96, color: Colors.white70) : ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(v.thumb!, fit: BoxFit.cover, frameBuilder: (_, child, frame, _) => frame == null ? const Center(child: Icon(Icons.music_note, size: 96, color: Colors.white70)) : child, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.music_note, size: 96, color: Colors.white70))))));
  }

  bool _fav(VideoDetail v) => v.free ? freeMusic.has(v.id) : v.source == 'local' ? local.find(v.id)?.favorite ?? false : v.liked;
  void _toggleFav(VideoDetail v) { if (v.free) { freeMusic.toggle(v); } else if (v.source == 'local') { final x = local.find(v.id); if (x != null) local.favorite(x); } else { toggleLike(context, v, () => setState(() {})); } }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, queue, local, freeMusic]), builder: (context, _) {
        final v = player.video, s = player.state, muted = Theme.of(context).colorScheme.onSurfaceVariant;
        if (v == null) return Message(Icons.music_off_outlined, queue.items.isEmpty ? 'Chưa phát gì.' : 'Hàng đợi còn ${queue.items.length} mục.', action: queue.items.isEmpty ? 'Tìm nhạc' : 'Phát tiếp hàng đợi', onAction: queue.items.isEmpty ? () => context.go('/music') : queue.resume);
        final controls = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _art(v),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s.title ?? v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)), Text(v.channel.name, style: TextStyle(color: muted))])),
            IconButton(tooltip: _fav(v) ? 'Bỏ yêu thích' : 'Yêu thích', onPressed: () => _toggleFav(v), icon: Icon(_fav(v) ? Icons.favorite : Icons.favorite_border)),
            const FloatButton(small: true),
            const SleepButton(),
          ]),
          if (s.error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(s.error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) {
            final max = s.duration.inMilliseconds.toDouble();
            return Column(children: [
              Slider(value: (drag ?? p.inMilliseconds.toDouble()).clamp(0, max <= 0 ? 0 : max), max: max <= 0 ? 1 : max, onChanged: max <= 0 ? null : (x) => setState(() => drag = x), onChangeEnd: (x) { drag = null; player.seek(Duration(milliseconds: x.round())); }),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(fmtDuration(p.inMilliseconds / 1000)), Text(fmtDuration(max / 1000))])),
            ]);
          }),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            const ShuffleButton(),
            IconButton(tooltip: 'Bài trước', iconSize: 32, onPressed: queue.prev, icon: const Icon(Icons.skip_previous)),
            IconButton.filled(tooltip: s.playing ? 'Tạm dừng' : 'Phát', iconSize: 38, onPressed: s.ended ? player.replay : player.toggle, icon: Icon(s.playing ? Icons.pause : Icons.play_arrow)),
            IconButton(tooltip: 'Bài sau', iconSize: 32, onPressed: queue.hasNext ? queue.next : null, icon: const Icon(Icons.skip_next)),
            const RepeatButton(),
          ]),
          Row(children: [IconButton(tooltip: player.muted ? 'Bật tiếng' : 'Tắt tiếng', onPressed: player.toggleMute, icon: Icon(player.muted ? Icons.volume_off : Icons.volume_up)), Expanded(child: Slider(value: player.muted ? 0 : player.volume, onChanged: player.setVolume))]),
          if (v.album case final a?) TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => context.push('/free-music/${Uri.encodeComponent(a['id'])}'), child: Text('${a['title']} · ${a['license']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text(v.youtube ? 'Video YouTube phát trong khung chính thức. ${player.canFloat ? 'Muốn xem khi sang tab khác, bấm Cửa sổ nổi.' : 'YouTube dừng khi tắt màn hình; đây là quy định của YouTube.'}' : v.background ? 'Nội dung này phát tiếp khi bạn sang ứng dụng khác hoặc tắt màn hình.' : Player.staysOpen ? 'Sang tab khác vẫn phát tiếp. Đóng trang thì dừng.' : 'Nội dung này không có quyền phát nền, sẽ dừng khi bạn rời ứng dụng.', style: TextStyle(color: muted, fontSize: 12.5)),
        ]);
        return LayoutBuilder(builder: (context, b) {
          final wide = b.maxWidth >= 980;
          final page = SingleChildScrollView(physics: const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), padding: const EdgeInsets.all(20), child: Flex(direction: wide ? Axis.horizontal : Axis.vertical, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: wide ? 3 : 0, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: controls))),
            const SizedBox(width: 24, height: 24),
            Expanded(flex: wide ? 2 : 0, child: queue.items.isEmpty && upNext.related.isNotEmpty ? const MixPanel(maxHeight: 560) : const QueueView(embedded: true)),
          ]));
          return b.maxWidth < 700 ? SwipeDown(child: page) : page;
        });
      });
}

class ShuffleButton extends StatelessWidget {
  const ShuffleButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: queue, builder: (context, _) => IconButton(tooltip: queue.shuffle ? 'Tắt trộn' : 'Trộn', isSelected: queue.shuffle, onPressed: () => queue.setShuffle(!queue.shuffle), icon: Icon(Icons.shuffle, color: queue.shuffle ? Theme.of(context).colorScheme.primary : null)));
}

class RepeatButton extends StatelessWidget {
  const RepeatButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: queue, builder: (context, _) => IconButton(
      tooltip: const {Repeat.off: 'Lặp: tắt', Repeat.all: 'Lặp: cả hàng đợi', Repeat.one: 'Lặp: một bài'}[queue.repeat],
      onPressed: () => queue.setRepeat(Repeat.values[(queue.repeat.index + 1) % 3]), icon: Icon(queue.repeat == Repeat.one ? Icons.repeat_one : Icons.repeat, color: queue.repeat == Repeat.off ? null : Theme.of(context).colorScheme.primary)));
}

class QueuePage extends StatelessWidget {
  const QueuePage({super.key});
  @override
  Widget build(BuildContext context) => const SingleChildScrollView(padding: EdgeInsets.only(bottom: 24), child: QueueView());
}

class QueueView extends StatelessWidget {
  const QueueView({super.key, this.embedded = false});
  final bool embedded;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([queue, player]), builder: (context, _) {
        final s = Theme.of(context).colorScheme, q = queue.items;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageTitle(embedded ? 'Hàng đợi (${q.length})' : 'Hàng đợi', actions: [
            const ShuffleButton(), const RepeatButton(),
            if (q.isNotEmpty) IconButton(tooltip: 'Xóa hàng đợi', onPressed: () async { if (await confirm(context, 'Xóa hàng đợi?', 'Playlist và lịch sử không bị ảnh hưởng.', 'Xóa')) queue.clear(); }, icon: const Icon(Icons.delete_sweep_outlined)),
          ]),
          if (!embedded) Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const AutoNextSwitch(),
            if (q.isNotEmpty && !queue.active) FilledButton.icon(onPressed: queue.resume, icon: const Icon(Icons.play_arrow), label: Text(queue.savedPosition > 5 ? 'Phát tiếp từ ${fmtDuration(queue.savedPosition)}' : 'Phát')),
            if (api.signedIn) OutlinedButton.icon(onPressed: () => guard(context, () async { final d = await queue.takeFromOther(); notice(d == null ? 'Chưa có hàng đợi từ thiết bị khác' : 'Đã lấy hàng đợi từ $d'); }), icon: const Icon(Icons.devices), label: const Text('Lấy từ thiết bị khác')),
          ])),
          if (q.isEmpty) const Message(Icons.queue_music, 'Hàng đợi trống.\nBấm dấu ba chấm ở một video để thêm vào.'),
          ReorderableListView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), buildDefaultDragHandles: false, itemCount: q.length, onReorderItem: queue.move, itemBuilder: (_, i) {
            final x = q[i], on = i == queue.index;
            return ListTile(key: ObjectKey(x), selected: on, selectedTileColor: s.surfaceContainerHigh, contentPadding: const EdgeInsets.only(left: 16, right: 4),
              leading: SizedBox(width: 72, child: x.v.kind == 'audio' ? Cover(x.v.thumb ?? local.find(x.v.id)?.thumb) : Thumb(x.v)), title: Text(x.v.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(x.error != null ? 'Không phát được: ${x.error}' : on && queue.active ? 'Đang phát' : x.v.youtube ? '${x.v.channel.name} · YouTube' : x.v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: x.error != null ? TextStyle(color: s.error) : null),
              onTap: () => queue.jump(i),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(tooltip: 'Bỏ khỏi hàng đợi', onPressed: () => queue.removeAt(i), icon: const Icon(Icons.close)), ReorderableDragStartListener(index: i, child: const Tooltip(message: 'Kéo để đổi thứ tự', child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle))))]));
          }),
        ]);
      });
}

/// Nhạc trong kho và nhạc trên máy; tìm nhạc có ngữ cảnh riêng.
class MusicPage extends StatelessWidget {
  const MusicPage({super.key});
  @override
  Widget build(BuildContext context) => PagedVideos(
        header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageTitle('Nhạc', actions: [
            IconButton(tooltip: 'Tìm nhạc', onPressed: () => context.push('/search?k=music'), icon: const Icon(Icons.search)),
            IconButton(tooltip: 'Đang phát', onPressed: () => context.push('/now'), icon: const Icon(Icons.graphic_eq)),
          ]),
          const FreeMusicStrip(),
          ListenableBuilder(listenable: local, builder: (context, _) { final a = [for (final x in local.items) if (x.audio) x]; return a.isEmpty ? const SizedBox.shrink() : Column(children: [const SourceTitle('Nhạc trên máy', 'Chỉ nằm trên thiết bị này'), for (final x in a.take(8)) LocalTile(x, among: a)]); }),
        ]),
        fetch: (l, o) => api.videos('/feed', {'limit': l, 'offset': o, 'category': 'music', 'kind': 'video'}),
        youtube: const YouTubeSection(path: '/youtube/popular', query: {'category': 'music'}, autoPages: 1),
        empty: const Message(Icons.music_off_outlined, 'Kho chưa có nhạc.'),
      );
}
