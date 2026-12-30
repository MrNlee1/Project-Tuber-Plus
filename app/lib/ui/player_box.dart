import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../local_files.dart';
import '../local_media.dart';
import '../models.dart';
import 'play_panel.dart';
import 'stage.dart';

/// Khung hình kèm điều khiển. Dùng ở trang xem, toàn màn hình và PiP.
class PlayerBox extends StatefulWidget {
  const PlayerBox({super.key, this.compact = false});
  final bool compact;
  @override
  State<PlayerBox> createState() => _PlayerBoxState();
}

class _PlayerBoxState extends State<PlayerBox> {
  bool show = true;
  Timer? hide;
  double? drag;
  final focus = FocusNode();
  @override
  void initState() { super.initState(); poke(); }
  @override
  void dispose() { hide?.cancel(); focus.dispose(); super.dispose(); }

  void poke() {
    hide?.cancel();
    hide = Timer(const Duration(seconds: 3), () { if (mounted && player.state.playing) setState(() => show = false); });
    if (!show && mounted) setState(() => show = true);
  }

  KeyEventResult onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space) { player.toggle(); }
    else if (k == LogicalKeyboardKey.arrowLeft) { player.seekBy(-5); }
    else if (k == LogicalKeyboardKey.arrowRight) { player.seekBy(5); }
    else if (k == LogicalKeyboardKey.keyF) { player.setFullscreen(!player.fullscreen); }
    else if (k == LogicalKeyboardKey.keyM) { player.toggleMute(); }
    else if (k == LogicalKeyboardKey.keyC) { if (!player.toggleSubtitle()) notice('Video này không có phụ đề'); }
    else if (k == LogicalKeyboardKey.escape && player.fullscreen) { player.setFullscreen(false); }
    else { return KeyEventResult.ignored; }
    poke();
    return KeyEventResult.handled;
  }

  Widget _btn(IconData i, String tip, VoidCallback f, {double size = 24}) => IconButton(onPressed: () { f(); poke(); }, tooltip: tip, icon: Icon(i, color: Colors.white, size: size));

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, queue]), builder: (context, _) {
        final v = player.video, s = player.state;
        if (v == null) return const ColoredBox(color: Colors.black);
        final visible = show || !s.playing;
        return Focus(focusNode: focus, autofocus: !widget.compact, onKeyEvent: onKey, child: MouseRegion(onHover: (_) => poke(), child: ColoredBox(color: Colors.black, child: Stack(fit: StackFit.expand, children: [
          player.engine.view(BoxFit.contain),
          Positioned.fill(child: Semantics(label: 'Khung video', child: GestureDetector(behavior: HitTestBehavior.opaque,
              onTap: () { focus.requestFocus(); final touch = MediaQuery.sizeOf(context).shortestSide < 600; if (touch && !visible) { poke(); } else { player.toggle(); poke(); } },
              onDoubleTap: widget.compact ? null : () => player.setFullscreen(!player.fullscreen)))),
          if (s.buffering && s.error == null) const Center(child: CircularProgressIndicator()),
          if (s.error != null) Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(s.error!, style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 8),
            FilledButton(onPressed: player.retry, child: const Text('Thử lại')),
          ])),
          AnimatedOpacity(duration: const Duration(milliseconds: 180), opacity: visible ? 1 : 0, child: IgnorePointer(ignoring: !visible, child: Align(alignment: Alignment.bottomCenter, child: Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Colors.black87, Colors.transparent])),
            padding: const EdgeInsets.fromLTRB(8, 24, 8, 4),
            child: LayoutBuilder(builder: (context, b) => Column(mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) {
                final max = s.duration.inMilliseconds.toDouble();
                return SizedBox(height: 24, child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6), inactiveTrackColor: Colors.white30),
                    child: Slider(semanticFormatterCallback: (x) => fmtDuration(x / 1000), value: (drag ?? p.inMilliseconds.toDouble()).clamp(0, max), max: max <= 0 ? 1 : max, onChanged: max <= 0 ? null : (x) { setState(() => drag = x); poke(); }, onChangeEnd: (x) { drag = null; player.seek(Duration(milliseconds: x.round())); })));
              }),
              IconButtonTheme(data: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: Size.square(b.maxWidth < 460 ? 40 : 48), padding: EdgeInsets.zero, tapTargetSize: b.maxWidth < 460 ? MaterialTapTargetSize.shrinkWrap : null)), child: Row(children: [
                _btn(s.ended ? Icons.replay : s.playing ? Icons.pause : Icons.play_arrow, s.playing ? 'Tạm dừng' : 'Phát', s.ended ? player.replay : player.toggle, size: 28),
                if (!widget.compact) ...[
                  if (queue.items.isNotEmpty && b.maxWidth > 560) ...[_btn(Icons.skip_previous, 'Bài trước', queue.prev), _btn(Icons.skip_next, 'Bài sau', queue.next)],
                  _btn(player.muted ? Icons.volume_off : Icons.volume_up, player.muted ? 'Bật tiếng' : 'Tắt tiếng', player.toggleMute),
                  if (b.maxWidth > 620) SizedBox(width: 90, child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), inactiveTrackColor: Colors.white30, activeTrackColor: Colors.white, thumbColor: Colors.white), child: Slider(value: player.muted ? 0 : player.volume, onChanged: player.setVolume))),
                ],
                ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) => Text('${fmtDuration(p.inMilliseconds / 1000)} / ${fmtDuration(s.duration.inMilliseconds / 1000)}', style: const TextStyle(color: Colors.white, fontSize: 13))),
                const Spacer(),
                if (!widget.compact) ...[
                  PopupMenuButton<void>(tooltip: 'Phụ đề', icon: Icon(player.subtitle == null ? Icons.closed_caption_off : Icons.closed_caption, color: Colors.white), itemBuilder: (_) => [
                    if (v.subtitles.isEmpty) const PopupMenuItem(enabled: false, child: Text('Video này không có phụ đề')) else PopupMenuItem(onTap: () => player.setSubtitle(null), child: Text('Tắt phụ đề${player.subtitle == null ? ' ✓' : ''}')),
                    for (final x in v.subtitles) PopupMenuItem(onTap: () => player.setSubtitle(x), child: Text('${x.label} · ${x.origin}${player.subtitle?.url == x.url ? ' ✓' : ''}')),
                    PopupMenuItem(onTap: () => addSubtitle(v), child: const Text('Thêm file phụ đề (.srt, .vtt)')),
                  ]),
                  if (b.maxWidth >= 460) PopupMenuButton<double>(tooltip: 'Tốc độ', icon: const Icon(Icons.speed, color: Colors.white), initialValue: player.rate, onSelected: player.setRate, itemBuilder: (_) => [for (final r in [.5, .75, 1.0, 1.25, 1.5, 2.0]) PopupMenuItem(value: r, child: Text(r == 1 ? 'Bình thường' : '${r}x'))]),
                  PopupMenuButton<String>(tooltip: 'Chất lượng', icon: const Icon(Icons.settings, color: Colors.white), initialValue: player.quality ?? 'auto', onSelected: (q) => player.setQuality(q == 'auto' ? null : q), itemBuilder: (_) => [
                    const PopupMenuItem(value: 'auto', child: Text('Tự động')),
                    for (final r in v.renditions) PopupMenuItem(value: r.name, child: Text(r.name)),
                    if (b.maxWidth < 460) ...[
                      const PopupMenuDivider(),
                      for (final r in [.5, 1.0, 1.25, 1.5, 2.0]) PopupMenuItem(onTap: () => player.setRate(r), child: Text('Tốc độ ${r}x${player.rate == r ? ' ✓' : ''}')),
                    ],
                  ]),
                ],
                if (player.engine.supportsPip) _btn(Icons.picture_in_picture_alt, player.pip ? 'Thoát Picture-in-Picture' : 'Picture-in-Picture', () => player.engine.togglePip().catchError((Object _) {})),
                if (!widget.compact) _btn(player.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen, player.fullscreen ? 'Thoát toàn màn hình' : 'Toàn màn hình', () => player.setFullscreen(!player.fullscreen)),
              ])),
            ])),
          )))),
        ]))));
      });
}

/// Phụ đề người xem tự thêm, chỉ dùng trên máy này trong lần xem này.
Future<void> addSubtitle(VideoDetail v) async {
  final f = await pickSubtitle();
  if (f == null) return;
  try {
    final s = Subtitle('user', f.name, Uri.dataFromString(toVtt(f.text), mimeType: 'text/vtt', encoding: utf8, base64: true).toString(), origin: 'bạn thêm');
    v.subtitles.add(s);
    if (player.isCurrent(v.id)) player.setSubtitle(s, remember: false);
  } on FormatException catch (e) { notice(e.message); }
}

class _MiniButtons extends StatelessWidget {
  const _MiniButtons();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: player.state.playing ? 'Tạm dừng' : 'Phát', onPressed: player.toggle, icon: Icon(player.state.playing ? Icons.pause : Icons.play_arrow)),
        if (queue.hasNext) IconButton(tooltip: 'Bài sau', onPressed: queue.next, icon: const Icon(Icons.skip_next)),
        const FloatButton(small: true),
        IconButton(tooltip: 'Đóng trình phát', onPressed: player.close, icon: const Icon(Icons.close)),
      ]);
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) { final d = player.state.duration.inMilliseconds; return LinearProgressIndicator(value: d == 0 ? 0 : (p.inMilliseconds / d).clamp(0, 1), minHeight: 2); });
}

Widget miniPicture(VideoDetail v) => v.youtube ? const StageAnchor() : v.kind == 'audio' ? ColoredBox(color: Colors.black26, child: v.thumb == null ? const Center(child: Icon(Icons.music_note, size: 32)) : Image.network(v.thumb!, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.music_note, size: 32)))) : IgnorePointer(child: player.engine.view(BoxFit.contain));

/// Điện thoại: thanh dưới cùng.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), v = player.video!;
    return Material(color: t.colorScheme.surfaceContainer, elevation: 8, child: Column(mainAxisSize: MainAxisSize.min, children: [
      const _MiniProgress(),
      SizedBox(height: 64, child: Row(children: [
        Expanded(child: Semantics(button: true, label: 'Mở lại ${v.title}', child: InkWell(onTap: onOpen, child: Row(children: [
          SizedBox(width: 114, height: 64, child: miniPicture(v)),
          const SizedBox(width: 12),
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.colorScheme.onSurfaceVariant)),
          ])),
        ])))),
        const _MiniButtons(),
        const SizedBox(width: 4),
      ])),
    ]));
  }
}

/// Thẻ nổi góc dưới bên phải. Khung YouTube không nhỏ hơn 200x200 và không bị gì đè lên, theo điều khoản của YouTube.
class MiniCard extends StatelessWidget {
  const MiniCard({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), v = player.video!, phone = MediaQuery.sizeOf(context).width < 700, w = phone ? 220.0 : 360.0;
    return Material(color: t.colorScheme.surfaceContainerHigh, elevation: 12, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: SizedBox(width: w, child: Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: w, height: phone ? 200 : w * 9 / 16, child: v.youtube ? miniPicture(v) : InkWell(onTap: onOpen, child: miniPicture(v))),
      if (!v.youtube) const _MiniProgress(),
      SizedBox(height: 52, child: Row(children: [
        Expanded(child: Semantics(button: true, label: 'Mở lại ${v.title}', child: InkWell(onTap: onOpen, child: SizedBox(height: 52, child: Padding(padding: const EdgeInsets.only(left: 12), child: Align(alignment: Alignment.centerLeft, child: ExcludeSemantics(child: Text(player.state.title ?? v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))))))))),
        const _MiniButtons(),
      ])),
    ])));
  }
}
