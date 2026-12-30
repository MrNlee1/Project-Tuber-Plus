import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../models.dart';
import 'play_panel.dart';
import 'player_box.dart';

/// Thanh điều khiển chung: phủ lên hình với video trong kho và file trên máy, nằm dưới khung với YouTube
/// (điều khoản của YouTube không cho phủ gì lên trình phát). Trái: phát, trước, sau, tiếng, thời gian. Phải: phụ đề, cài đặt, các kiểu cửa sổ.
class ControlBar extends StatefulWidget {
  const ControlBar({super.key, this.compact = false, this.onUse});
  final bool compact;

  /// Người dùng vừa thao tác: giữ thanh hiện thêm.
  final VoidCallback? onUse;
  @override
  State<ControlBar> createState() => _ControlBarState();
}

class _ControlBarState extends State<ControlBar> {
  double? drag;
  void _used() => widget.onUse?.call();
  Widget _btn(IconData i, String tip, VoidCallback? f, {double size = 24}) => IconButton(onPressed: f == null ? null : () { f(); _used(); }, tooltip: tip, disabledColor: Colors.white30, color: Colors.white, icon: Icon(i, size: size));

  void _full() {
    final v = player.video;
    if (v == null) return;
    if (!v.youtube) return player.setFullscreen(!player.fullscreen);
    if (!player.engine.expand()) notice(player.engine.floating ? 'Video đang ở cửa sổ nổi' : 'Hãy bấm nút toàn màn hình trong khung YouTube');
  }

  /// Về trang trước, video thu vào khung nhỏ và phát tiếp.
  void _mini() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, queue, upNext, theater]), builder: (context, _) {
        final v = player.video, s = player.state;
        if (v == null) return const SizedBox(height: 72);
        return LayoutBuilder(builder: (context, b) {
          final small = b.maxWidth < 520, paged = !widget.compact && !player.fullscreen && player.owner == null, wide = MediaQuery.sizeOf(context).width >= 1000;
          final skip = !widget.compact && player.owner == null, float = !widget.compact && player.canFloat && !player.fullscreen;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) {
              final top = s.duration.inMilliseconds.toDouble();
              return SizedBox(height: 24, child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6), inactiveTrackColor: Colors.white30),
                  child: Slider(semanticFormatterCallback: (x) => fmtDuration(x / 1000), value: (drag ?? p.inMilliseconds.toDouble()).clamp(0, max(top, 0)), max: top <= 0 ? 1 : top, onChanged: top <= 0 ? null : (x) { setState(() => drag = x); _used(); }, onChangeEnd: (x) { drag = null; player.seek(Duration(milliseconds: x.round())); })));
            }),
            IconButtonTheme(data: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: Size.square(small ? 40 : 46), padding: EdgeInsets.zero, tapTargetSize: small ? MaterialTapTargetSize.shrinkWrap : null)), child: Row(children: [
              _btn(s.ended ? Icons.replay : s.playing ? Icons.pause : Icons.play_arrow, s.playing ? 'Tạm dừng' : 'Phát', s.ended ? player.replay : player.toggle, size: 28),
              if (skip) ...[_btn(Icons.skip_previous, 'Bài trước', () => upNext.step(-1)), _btn(Icons.skip_next, 'Bài sau', upNext.canSkip ? () => upNext.step(1) : null)],
              if (!widget.compact && !small) _btn(player.muted ? Icons.volume_off : Icons.volume_up, player.muted ? 'Bật tiếng' : 'Tắt tiếng', player.toggleMute),
              if (!widget.compact && b.maxWidth > 700) SizedBox(width: 90, child: SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), inactiveTrackColor: Colors.white30, activeTrackColor: Colors.white, thumbColor: Colors.white), child: Slider(value: player.muted ? 0 : player.volume, onChanged: player.setVolume))),
              Expanded(child: Padding(padding: const EdgeInsets.only(left: 4), child: ValueListenableBuilder(valueListenable: player.position, builder: (_, p, _) => Text('${fmtDuration(p.inMilliseconds / 1000)} / ${fmtDuration(s.duration.inMilliseconds / 1000)}', maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: const TextStyle(color: Colors.white, fontSize: 13))))),
              if (!widget.compact) ...[
                if (v.youtube) _btn(player.engine.captions ? Icons.closed_caption : Icons.closed_caption_off, 'Phụ đề', () async { await player.engine.toggleCaptions(); if (mounted) setState(() {}); })
                else PopupMenuButton<void>(tooltip: 'Phụ đề', icon: Icon(player.subtitle == null ? Icons.closed_caption_off : Icons.closed_caption, color: Colors.white), itemBuilder: (_) => [
                  if (v.subtitles.isEmpty) const PopupMenuItem(enabled: false, child: Text('Video này không có phụ đề')) else PopupMenuItem(onTap: () => player.setSubtitle(null), child: Text('Tắt phụ đề${player.subtitle == null ? ' ✓' : ''}')),
                  for (final x in v.subtitles) PopupMenuItem(onTap: () => player.setSubtitle(x), child: Text('${x.label} · ${x.origin}${player.subtitle?.url == x.url ? ' ✓' : ''}')),
                  PopupMenuItem(onTap: () => addSubtitle(v), child: const Text('Thêm file phụ đề (.srt, .vtt)')),
                ]),
                PopupMenuButton<void>(tooltip: 'Cài đặt phát', position: v.youtube ? PopupMenuPosition.under : null, icon: const Icon(Icons.settings, color: Colors.white), itemBuilder: (_) => [
                  if (small) ...[
                    PopupMenuItem(onTap: player.toggleMute, child: Text(player.muted ? 'Bật tiếng' : 'Tắt tiếng')),
                    if (paged) PopupMenuItem(onTap: _mini, child: const Text('Thu nhỏ video')),
                    if (float) PopupMenuItem(onTap: player.toggleFloat, child: Text(player.engine.floating ? 'Đưa video về trang' : 'Mở cửa sổ nổi')),
                    const PopupMenuDivider(),
                  ],
                  const PopupMenuItem(enabled: false, height: 32, child: Text('Chất lượng')),
                  if (v.youtube) const PopupMenuItem(enabled: false, height: 32, child: Text('Chọn ở bánh răng trong khung YouTube', style: TextStyle(fontSize: 13))) else ...[
                    PopupMenuItem(height: 40, onTap: () => player.setQuality(null), child: Text('Tự động${player.quality == null ? ' ✓' : ''}')),
                    for (final r in v.renditions) PopupMenuItem(height: 40, onTap: () => player.setQuality(r.name), child: Text('${r.name}${player.quality == r.name ? ' ✓' : ''}')),
                  ],
                  const PopupMenuItem(enabled: false, height: 32, child: Text('Tốc độ')),
                  for (final r in const [.5, .75, 1.0, 1.25, 1.5, 2.0]) PopupMenuItem(height: 40, onTap: () => player.setRate(r), child: Text('${r == 1 ? 'Bình thường' : '${r}x'}${player.rate == r ? ' ✓' : ''}')),
                ]),
                if (float && !small) _btn(player.engine.floating ? Icons.open_in_browser : Icons.picture_in_picture_alt, player.engine.floating ? 'Đưa video về trang' : 'Mở cửa sổ nổi', player.toggleFloat),
                if (paged && !small) _btn(Icons.close_fullscreen, 'Thu nhỏ video', _mini),
                if (paged && wide) _btn(theater.value ? Icons.crop_7_5 : Icons.crop_landscape, theater.value ? 'Thoát chế độ rạp' : 'Chế độ rạp chiếu phim', toggleTheater),
              ],
              if (widget.compact || !kIsWeb && player.engine.supportsPip) _btn(Icons.picture_in_picture_alt, player.pip ? 'Thoát Picture-in-Picture' : 'Picture-in-Picture', () => player.engine.togglePip().catchError((Object _) {})),
              if (!widget.compact) _btn(player.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen, player.fullscreen ? 'Thoát toàn màn hình' : 'Toàn màn hình', _full),
            ])),
          ]);
        });
      });
}

/// Thanh điều khiển nằm dưới khung YouTube.
class YouTubeBar extends StatelessWidget {
  const YouTubeBar({super.key});
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black, child: Padding(padding: EdgeInsets.fromLTRB(8, 2, 8, 4), child: ControlBar()));
}
