import 'package:flutter/material.dart' hide Thumb;

import '../app_state.dart';
import '../ktv.dart';
import '../models.dart';
import '../player/youtube_engine.dart';
import 'player_box.dart';
import 'stage.dart';
import 'voice_button.dart';
import 'widgets.dart';
import 'youtube.dart';

/// Phòng hát: sân khấu bên trái, chọn bài và hàng chờ bên phải (điện thoại: xếp dọc).
class KtvPage extends StatefulWidget {
  const KtvPage({super.key});
  @override
  State<KtvPage> createState() => _KtvPageState();
}

class _KtvPageState extends State<KtvPage> {
  final text = TextEditingController();
  String q = '';
  int tab = 0;

  @override
  void initState() {
    super.initState();
    ktv.active = true;
    player.addListener(ktv.onPlayer);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ktv.restore();
      final c = ktv.current;
      if (c == null) return; // chưa chọn bài: video đang xem phát tiếp ở khung nhỏ
      if (player.isCurrent(c.id)) { player.setOwner('ktv'); } else if (player.video == null) { ktv.play(c); } else { ktv.park(); }
    });
  }

  @override
  void dispose() {
    ktv.active = false;
    Future.microtask(() { if (player.owner == 'ktv') player.setOwner(null); });
    player.removeListener(ktv.onPlayer);
    text.dispose();
    super.dispose();
  }

  void submit(String s) {
    final id = youtubeId(s);
    if (id == null) { setState(() => q = s.trim()); return; }
    text.clear();
    ktv.add(Video.of({'source': 'youtube', 'id': id, 'title': 'Video YouTube $id', 'url': 'https://www.youtube.com/watch?v=$id'}));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: ktv, builder: (context, _) => LayoutBuilder(builder: (context, b) {
        final wide = b.maxWidth >= 820;
        // Giữ nguyên vị trí sân khấu trong cây widget: dời đi sẽ làm trình phát YouTube tải lại từ đầu.
        return Flex(direction: wide ? Axis.horizontal : Axis.vertical, children: [
          Expanded(flex: wide || ktv.big ? 1 : 0, key: const ValueKey('stage'), child: wide || ktv.big ? _stage(context, null) : _stage(context, b.maxWidth * 9 / 16)),
          if (!ktv.big) wide ? SizedBox(width: (b.maxWidth * .36).clamp(320, 460), child: _panel()) : Expanded(child: _panel()),
        ]);
      }));

  Widget _stage(BuildContext context, double? height) {
    final c = ktv.current;
    final screen = ColoredBox(color: Colors.black, child: c == null
        ? const Center(child: Text('Chọn một bài để bắt đầu hát', style: TextStyle(color: Colors.white70, fontSize: 18)))
        : ktv.error != null ? (c.youtube ? _External(c, ktv.error!) : Center(child: Text(ktv.error!, style: const TextStyle(color: Colors.white))))
        : c.youtube ? (canEmbed ? const Center(child: AspectRatio(aspectRatio: 16 / 9, child: StageAnchor())) : _External(c, 'Bản Windows mở video YouTube ở bên ngoài.')) : const PlayerBox());
    return Column(mainAxisSize: MainAxisSize.min, children: [
      height == null ? Expanded(child: screen) : SizedBox(height: height, width: double.infinity, child: screen),
      _bar(context, c),
    ]);
  }

  Widget _bar(BuildContext context, Video? c) {
    final s = Theme.of(context).colorScheme, up = ktv.queue.firstOrNull;
    return Material(color: s.surfaceContainer, child: Padding(padding: const EdgeInsets.fromLTRB(16, 6, 8, 6), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(ktv.title ?? c?.title ?? 'Phòng hát Karaoke', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: ktv.big ? 22 : 16)),
        Text(up == null ? 'Chưa có bài tiếp theo' : 'Tiếp theo: ${up.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: s.onSurfaceVariant, fontSize: ktv.big ? 17 : 13)),
      ])),
      IconButton(tooltip: 'Hát lại', onPressed: c == null ? null : ktv.replay, icon: const Icon(Icons.replay)),
      IconButton(tooltip: 'Bài tiếp theo', onPressed: c == null && up == null ? null : ktv.next, icon: const Icon(Icons.skip_next)),
      IconButton(tooltip: ktv.big ? 'Thu nhỏ sân khấu' : 'Mở rộng sân khấu', onPressed: () => ktv.setBig(!ktv.big), icon: Icon(ktv.big ? Icons.close_fullscreen : Icons.open_in_full)),
    ])));
  }

  Widget _panel() => Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 8), child: TextField(controller: text, onSubmitted: submit, textInputAction: TextInputAction.search,
            decoration: InputDecoration(labelText: 'Tìm bài hát hoặc dán liên kết YouTube', prefixIcon: const Icon(Icons.search), suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [VoiceButton((t) { text.text = t; submit(t); }), IconButton(tooltip: 'Tìm bài', onPressed: () => submit(text.text), icon: const Icon(Icons.arrow_forward))])))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: SizedBox(width: double.infinity, child: SegmentedButton<int>(showSelectedIcon: false,
            segments: [const ButtonSegment(value: 0, label: Text('Chọn bài')), ButtonSegment(value: 1, label: Text('Hàng chờ (${ktv.queue.length})'))], selected: {tab}, onSelectionChanged: (s) => setState(() => tab = s.first)))),
        Expanded(child: tab == 0 ? _Results(key: ValueKey(q), q: q, onAdd: ktv.add) : _queue()),
      ]);

  Widget _queue() => ktv.queue.isEmpty ? const Message(Icons.queue_music, 'Hàng chờ trống') : ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
        for (final (i, v) in ktv.queue.indexed) ListTile(
          leading: Text('${i + 1}', style: const TextStyle(fontSize: 18)), minLeadingWidth: 24, title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis), onTap: () => ktv.playFromQueue(i),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (i > 0) IconButton(tooltip: 'Ưu tiên', onPressed: () => ktv.prioritize(i), icon: const Icon(Icons.vertical_align_top)),
            IconButton(tooltip: 'Xóa khỏi hàng chờ', onPressed: () => ktv.removeAt(i), icon: const Icon(Icons.close)),
          ])),
        TextButton(onPressed: ktv.clear, child: const Text('Xóa hết')),
      ]);
}

class _Results extends StatelessWidget {
  const _Results({super.key, required this.q, required this.onAdd});
  final String q;
  final void Function(Video) onAdd;

  Widget _head(BuildContext c, String t, String note) => Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)), Text(note, style: TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant, fontSize: 13)),
      ]));
  Widget _tile(Video v) => ListTile(
        leading: SizedBox(width: 80, child: Thumb(v)), title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis), subtitle: Text(v.channel.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => onAdd(v), trailing: IconButton(tooltip: 'Hát ngay', onPressed: () => ktv.play(v), icon: const Icon(Icons.mic)));

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        _head(context, q.isEmpty ? 'Nhạc trong kho TuBer Plus' : 'Kho TuBer Plus', 'Không có quảng cáo'),
        Loader<List<Video>>(live: false, load: () => q.isEmpty ? api.videos('/feed', {'category': 'music', 'limit': 24}) : api.videos('/search', {'q': q, 'limit': 24}),
            builder: (_, items, _) => items.isEmpty ? Padding(padding: const EdgeInsets.all(16), child: Text(q.isEmpty ? 'Kho chưa có video âm nhạc nào.' : 'Kho chưa có bài "$q".')) : Column(children: [for (final v in items) _tile(v)])),
        if (q.isNotEmpty) ...[
          _head(context, 'YouTube', 'Phát bằng trình phát chính thức, có thể có quảng cáo của YouTube'),
          Loader<(bool, List<Video>)>(live: false, load: () async => (await api.get('/youtube/status'))['enabled'] ? (true, await api.videos('/youtube/search', {'q': karaokeQuery(q)})) : (false, <Video>[]),
              builder: (_, r, _) => !r.$1
                  ? Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      const Text('Máy chủ chưa bật tìm kiếm YouTube. Bạn vẫn có thể tìm trên YouTube, sao chép liên kết rồi dán vào ô phía trên.'),
                      OutlinedButton.icon(onPressed: () => openYouTube('https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(karaokeQuery(q))}'), icon: const Icon(Icons.open_in_new), label: const Text('Tìm trên YouTube')),
                    ]))
                  : r.$2.isEmpty ? const Padding(padding: EdgeInsets.all(16), child: Text('Không có kết quả')) : Column(children: [for (final v in r.$2) _tile(v)])),
        ],
      ]);
}

/// Khung YouTube chính thức, giữ nguyên điều khiển và quảng cáo của YouTube. Không phủ gì lên trên.
class _External extends StatelessWidget {
  const _External(this.v, this.text);
  final Video v;
  final String text;
  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
        Text(text, style: const TextStyle(color: Colors.white)),
        FilledButton.icon(onPressed: () => openYouTube(v.url ?? 'https://www.youtube.com/watch?v=${v.id}'), icon: const Icon(Icons.open_in_new), label: const Text('Mở trên YouTube')),
      ]));
}
