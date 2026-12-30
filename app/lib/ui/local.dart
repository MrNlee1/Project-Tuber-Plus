import 'package:flutter/material.dart' hide Thumb;
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../local_files.dart';
import '../local_media.dart';
import '../models.dart';
import 'widgets.dart';

String fmtBytes(int n) => n < 1024 ? '$n B' : n < 1048576 ? '${(n / 1024).toStringAsFixed(0)} KB' : n < 1073741824 ? '${(n / 1048576).toStringAsFixed(1)} MB' : '${(n / 1073741824).toStringAsFixed(2)} GB';

Future<void> pickFiles(BuildContext context, {bool folder = false}) => guard(context, () async {
      final r = await local.pick(folder: folder);
      if (r.added + r.bad > 0) notice('Đã thêm ${r.added} file${r.bad > 0 ? ', bỏ qua ${r.bad} file thiết bị này không phát được' : ''}');
    });

/// Ảnh bìa vuông của bài nhạc, hoặc nốt nhạc khi file không có ảnh.
class Cover extends StatelessWidget {
  const Cover(this.url, {super.key});
  final String? url;
  @override
  Widget build(BuildContext context) => SizedBox(height: 48, child: Center(child: url == null ? const Icon(Icons.music_note) : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(url!, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.music_note)))));
}

class LocalTile extends StatelessWidget {
  const LocalTile(this.x, {super.key, required this.among, this.playlist});
  final LocalItem x;
  final List<LocalItem> among;
  final String? playlist;
  Future<void> _play(BuildContext context) async {
    if (!local.ready(x)) { await pickFiles(context); if (!local.ready(x)) return; }
    final list = [for (final y in among) if (local.ready(y)) y.video];
    await queue.playAll(list, start: list.indexWhere((v) => v.id == x.id), resume: true);
    if (context.mounted) context.push('/now');
  }
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: SizedBox(width: 80, child: x.audio ? Cover(x.thumb) : Thumb(x.video)),
      title: Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis), subtitle: Text([if (!local.ready(x)) 'Cần chọn lại file', ?x.artist, ?x.album, x.format, fmtBytes(x.size), if (x.duration != null) fmtDuration(x.duration), if (x.position > 5) 'xem tới ${fmtDuration(x.position)}'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () => _play(context),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: x.favorite ? 'Bỏ yêu thích' : 'Yêu thích', onPressed: () => local.favorite(x), icon: Icon(x.favorite ? Icons.favorite : Icons.favorite_border)),
        PopupMenuButton<void>(tooltip: 'Tùy chọn khác', itemBuilder: (_) => [
          PopupMenuItem(onTap: () => queue.playNext(x.video), child: const Text('Phát tiếp theo')),
          PopupMenuItem(onTap: () => queue.add(x.video), child: const Text('Thêm vào hàng đợi')),
          for (final p in local.playlists.keys) if (!local.playlists[p]!.contains(x.id)) PopupMenuItem(onTap: () => local.inPlaylist(p, x.id, true), child: Text('Thêm vào "$p"')),
          PopupMenuItem(onTap: () async { final t = await askText(context, 'Playlist trên máy', label: 'Tên playlist', yes: 'Tạo'); if (t != null && t.trim().isNotEmpty) { local.createPlaylist(t.trim()); local.inPlaylist(t.trim(), x.id, true); } }, child: const Text('Thêm vào playlist mới')),
          if (playlist != null) PopupMenuItem(onTap: () => local.inPlaylist(playlist!, x.id, false), child: Text('Bỏ khỏi "$playlist"')),
          PopupMenuItem(onTap: () => local.remove(x), child: const Text('Bỏ khỏi danh sách (không xóa file)')),
        ]),
      ]));
}

class LocalPage extends StatefulWidget {
  const LocalPage({super.key});
  @override
  State<LocalPage> createState() => _LocalPageState();
}

class _LocalPageState extends State<LocalPage> {
  String q = '', sort = 'added', only = 'all';
  String? playlist;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: local, builder: (context, _) {
        final list = [for (final x in playlist != null && local.playlists.containsKey(playlist) ? local.of(playlist!) : local.items) if ([x.name, x.title, x.artist ?? '', x.album ?? ''].join('\n').toLowerCase().contains(q.toLowerCase()) && (only == 'all' || only == 'fav' && x.favorite || only == 'audio' && x.audio || only == 'video' && !x.audio)) x];
        if (playlist == null) list.sort((a, b) => switch (sort) { 'name' => a.title.toLowerCase().compareTo(b.title.toLowerCase()), 'size' => b.size - a.size, 'duration' => (b.duration ?? 0).compareTo(a.duration ?? 0), _ => b.added.compareTo(a.added) });
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          PageTitle('File trên máy', actions: [
            FilledButton.icon(onPressed: local.busy ? null : () => pickFiles(context), icon: const Icon(Icons.add), label: const Text('Chọn file')),
            if (canPickFolder) IconButton(tooltip: 'Chọn thư mục', onPressed: local.busy ? null : () => pickFiles(context, folder: true), icon: const Icon(Icons.create_new_folder_outlined)),
            if (local.items.isNotEmpty) IconButton(tooltip: 'Bỏ quyền đọc và xóa danh sách', onPressed: () async { if (await confirm(context, 'Bỏ toàn bộ file khỏi ứng dụng?', 'Ứng dụng thôi đọc các file này và quên vị trí xem, yêu thích, playlist trên máy. File gốc vẫn còn nguyên.', 'Bỏ hết')) await local.clear(); }, icon: const Icon(Icons.link_off)),
          ]),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text('Ứng dụng chỉ đọc file bạn chọn, không tự quét máy và không tải lên máy chủ.${keepsAccess ? '' : ' Tải lại trang thì cần chọn lại file; vị trí xem vẫn được nhớ.'}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          if (local.busy) const Padding(padding: EdgeInsets.all(24), child: LinearProgressIndicator()),
          if (local.items.isEmpty && !local.busy) const Message(Icons.folder_open, 'Chưa có file nào.') else ...[
            Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 4), child: Row(children: [
              Expanded(child: TextField(decoration: const InputDecoration(hintText: 'Tìm theo tên, ca sĩ, album', prefixIcon: Icon(Icons.search)), onChanged: (t) => setState(() => q = t.trim()))), const SizedBox(width: 12),
              DropdownButton(value: sort, underline: const SizedBox(), items: const [DropdownMenuItem(value: 'added', child: Text('Mới thêm')), DropdownMenuItem(value: 'name', child: Text('Tên')), DropdownMenuItem(value: 'size', child: Text('Dung lượng')), DropdownMenuItem(value: 'duration', child: Text('Thời lượng'))], onChanged: (s) => setState(() => sort = s!)),
            ])),
            Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 8), child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (k, l) in const [('all', 'Tất cả'), ('video', 'Video'), ('audio', 'Nhạc'), ('fav', 'Yêu thích')]) ChoiceChip(label: Text(l), selected: only == k, onSelected: (_) => setState(() => only = k)),
              for (final p in local.playlists.keys) InputChip(avatar: const Icon(Icons.playlist_play, size: 18), label: Text('$p (${local.of(p).length})'), selected: playlist == p, onSelected: (on) => setState(() => playlist = on ? p : null), onDeleted: () => local.removePlaylist(p), deleteButtonTooltipMessage: 'Xóa playlist trên máy'),
            ])),
            if (list.isEmpty) const Message(Icons.search_off, 'Không có file nào khớp.'),
            for (final x in list) LocalTile(x, key: ValueKey(x.id), among: list, playlist: playlist),
          ],
        ]);
      });
}
