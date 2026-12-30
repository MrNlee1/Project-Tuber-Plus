import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../brand.dart';
import '../models.dart';
import 'install_app.dart';
import 'player_box.dart';
import 'stage.dart';
import 'voice_button.dart';
import 'widgets.dart';

typedef _Nav = (String path, String label, IconData icon, IconData active);
const _side = <_Nav>[
  ('/', 'Trang chủ', Icons.home_outlined, Icons.home),
  ('/ktv', 'Hát Karaoke', Icons.mic_none, Icons.mic),
  ('/shorts', 'Video ngắn', Icons.smart_display_outlined, Icons.smart_display),
  ('/explore', 'Khám phá', Icons.explore_outlined, Icons.explore),
  ('/subscriptions', 'Kênh theo dõi', Icons.subscriptions_outlined, Icons.subscriptions),
  ('/music', 'Nhạc', Icons.music_note_outlined, Icons.music_note),
  ('/local', 'File trên máy', Icons.sd_storage_outlined, Icons.sd_storage),
  ('/queue', 'Hàng đợi', Icons.queue_music, Icons.queue_music),
  ('/history', 'Lịch sử', Icons.history, Icons.history),
  ('/playlists', 'Playlist', Icons.playlist_play, Icons.playlist_play),
  ('/likes', 'Video yêu thích', Icons.favorite_border, Icons.favorite),
  ('/uploads', 'Video đã tải lên', Icons.video_library_outlined, Icons.video_library),
  ('/library', 'Thư viện cá nhân', Icons.folder_outlined, Icons.folder),
  ('/settings', 'Cài đặt', Icons.settings_outlined, Icons.settings),
];
const _bottom = <_Nav>[
  ('/', 'Trang chủ', Icons.home_outlined, Icons.home),
  ('/shorts', 'Video ngắn', Icons.smart_display_outlined, Icons.smart_display),
  ('/ktv', 'Karaoke', Icons.mic_external_on_outlined, Icons.mic_external_on),
  ('/search', 'Tìm kiếm', Icons.search, Icons.search),
  ('/library', 'Thư viện', Icons.folder_outlined, Icons.folder),
  ('/me', 'Cá nhân', Icons.person_outline, Icons.person),
];

class Shell extends StatefulWidget {
  const Shell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  bool expanded = true;
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    player.addListener(upNext.onPlayer);
    upNext.onMove = _move;
    onNotice = _notice;
  }
  void _notice(String m) => WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) ScaffoldMessenger.maybeOf(context)?..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(m))); });
  @override
  void dispose() { player.removeListener(upNext.onPlayer); if (upNext.onMove == _move) upNext.onMove = null; if (onNotice == _notice) onNotice = null; search.dispose(); super.dispose(); }
  void _move(Video from, Video to) { if (mounted && widget.location == pageOf(from) && pageOf(to) != widget.location) context.pushReplacement(pageOf(to), extra: to); }
  void submit(String q) { if (q.trim().isNotEmpty) context.push('/search?q=${Uri.encodeQueryComponent(q.trim())}'); }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([player, ktv]), builder: (context, _) {
        final v = player.video;
        if (v != null && (player.fullscreen || player.pip)) {
          // Giữ trang bên dưới trong cây widget để khi thoát không mất vị trí cuộn.
          return Scaffold(backgroundColor: Colors.black, body: Stack(fit: StackFit.expand, children: [Offstage(child: widget.child), Positioned.fill(child: PlayerBox(compact: player.pip))]));
        }
        final w = MediaQuery.sizeOf(context).width, phone = w < 700, s = Theme.of(context).colorScheme, loc = widget.location;
        final big = loc == '/ktv' && ktv.big;
        final mini = v != null && player.owner == null && loc != pageOf(v) && loc != '/now';
        if (mini && v.youtube && !player.engine.floats) WidgetsBinding.instance.addPostFrameCallback((_) { if (player.isCurrent(v.id)) player.close(); }); // không có khung nhìn thấy được thì không phát
        final bar = mini && phone && !v.youtube; // điện thoại: thanh dưới cùng; khung YouTube phải đủ lớn nên luôn là thẻ nổi
        void open() => context.push(pageOf(v!), extra: v);
        return Scaffold(
          appBar: big || phone && loc == '/shorts' ? null : AppBar(
            automaticallyImplyLeading: false, titleSpacing: 12, toolbarHeight: 60,
            title: Row(children: [
              if (!phone) IconButton(tooltip: expanded ? 'Thu gọn thanh bên' : 'Mở thanh bên', onPressed: () => setState(() => expanded = !expanded), icon: const Icon(Icons.menu)),
              if (phone && context.canPop()) const BackButton(),
              InkWell(borderRadius: BorderRadius.circular(8), onTap: () => context.go('/'), child: Padding(padding: const EdgeInsets.all(6), child: Logo(compact: w < 400 && context.canPop() || w < 340))),
              if (!phone) ...[
                const SizedBox(width: 16),
                Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: SizedBox(height: 42, child: Row(children: [
                  Expanded(child: TextField(controller: search, onSubmitted: submit, textInputAction: TextInputAction.search, decoration: InputDecoration(hintText: 'Tìm kiếm', suffixIcon: VoiceButton((t) { search.text = t; submit(t); }), contentPadding: const EdgeInsets.symmetric(horizontal: 18), filled: true, fillColor: s.surfaceContainer, border: OutlineInputBorder(borderRadius: const BorderRadius.horizontal(left: Radius.circular(21)), borderSide: BorderSide(color: s.outlineVariant)), enabledBorder: OutlineInputBorder(borderRadius: const BorderRadius.horizontal(left: Radius.circular(21)), borderSide: BorderSide(color: s.outlineVariant))))),
                  Tooltip(message: 'Tìm kiếm', child: Material(color: s.surfaceContainerHigh, borderRadius: const BorderRadius.horizontal(right: Radius.circular(21)), child: InkWell(borderRadius: const BorderRadius.horizontal(right: Radius.circular(21)), onTap: () => submit(search.text), child: const SizedBox(width: 60, height: 42, child: Icon(Icons.search)))),),
                ]))))),
                const SizedBox(width: 16),
              ] else const Spacer(),
              if (phone) VoiceButton(submit),
              if (!phone) (w > 900 ? FilledButton.tonalIcon(onPressed: () => context.push('/upload'), icon: const Icon(Icons.upload), label: const Text('Tải lên')) : IconButton(tooltip: 'Tải lên', onPressed: () => context.push('/upload'), icon: const Icon(Icons.upload))),
              const _Bell(),
              ListenableBuilder(listenable: api, builder: (context, _) => IconButton(tooltip: api.signedIn ? 'Tài khoản' : 'Đăng nhập', onPressed: () => context.push(api.signedIn ? '/me' : '/login'), icon: api.me == null ? const Icon(Icons.account_circle_outlined) : Avatar(api.me!['name'], size: 32))),
            ]),
          ),
          body: Row(children: [
            if (!phone && !big) _Sidebar(location: loc, wide: expanded && w >= 1100),
            Expanded(key: const ValueKey('main'), child: StageHost(child: Stack(children: [
              Column(children: [const SessionBanner(), if (phone && loc == '/') const InstallHint(), Expanded(child: widget.child), if (bar) MiniPlayer(onOpen: open)]),
              if (mini && !bar) Positioned(right: phone ? 8 : 20, bottom: phone ? 8 : 20, child: MiniCard(onOpen: open)),
            ]))),
          ]),
          bottomNavigationBar: phone && !big ? NavigationBar(
            height: 64, labelPadding: const EdgeInsets.only(top: 2), labelTextStyle: WidgetStateProperty.resolveWith((x) => TextStyle(fontSize: w < 380 ? 10 : 11, letterSpacing: -.1, fontWeight: x.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: x.contains(WidgetState.selected) ? s.onSurface : s.onSurfaceVariant)), selectedIndex: _tab(loc),
            onDestinationSelected: (i) => context.go(_bottom[i].$1),
            destinations: [for (final n in _bottom) NavigationDestination(icon: Icon(n.$3), selectedIcon: Icon(n.$4), label: n.$2)],
          ) : null,
        );
      });
}

/// Hết phiên đăng nhập: báo rõ thay vì lặng lẽ đăng xuất. Thay đổi chưa gửi vẫn nằm trên máy.
class SessionBanner extends StatelessWidget {
  const SessionBanner({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([api, sync]), builder: (context, _) {
        if (!api.expired) return const SizedBox.shrink();
        final s = Theme.of(context).colorScheme, n = sync.waiting;
        return Material(color: s.tertiaryContainer, child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 8, 4), child: Row(children: [
          Icon(Icons.lock_clock, size: 20, color: s.onTertiaryContainer), const SizedBox(width: 10),
          Expanded(child: Text(n > 0 ? 'Phiên đăng nhập đã hết hạn. $n thay đổi đang được giữ trên máy.' : 'Phiên đăng nhập đã hết hạn.', style: TextStyle(color: s.onTertiaryContainer))),
          TextButton(onPressed: () => context.push('/login'), child: const Text('Đăng nhập lại')),
          IconButton(tooltip: 'Bỏ qua', onPressed: api.dismissExpired, icon: Icon(Icons.close, size: 18, color: s.onTertiaryContainer)),
        ])));
      });
}

/// Trang con thuộc mục nào ở thanh dưới.
int _tab(String loc) => loc == '/' || loc.startsWith('/channel') || loc.startsWith('/watch') || loc.startsWith('/youtube') ? 0
    : loc.startsWith('/shorts') ? 1
    : loc == '/ktv' ? 2
    : loc == '/search' || loc == '/explore' ? 3
    : const {'/me', '/settings', '/devices', '/storage', '/login', '/uploads', '/upload', '/notifications', '/subscriptions'}.contains(loc) ? 5 : 4;

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.location, required this.wide});
  final String location;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return SizedBox(width: wide ? 232 : 72, child: Material(color: Colors.transparent, child: ListView(padding: const EdgeInsets.all(8), children: [
      for (final n in _side) Padding(padding: const EdgeInsets.symmetric(vertical: 1), child: Tooltip(message: wide ? '' : n.$2, child: Semantics(selected: location == n.$1, child: InkWell(
        borderRadius: BorderRadius.circular(10), onTap: () => context.go(n.$1),
        child: Ink(height: 46, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: location == n.$1 ? s.surfaceContainerHigh : null), child: Row(mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
          if (wide) const SizedBox(width: 14),
          Icon(location == n.$1 ? n.$4 : n.$3, semanticLabel: wide ? null : n.$2),
          if (wide) ...[const SizedBox(width: 20), Expanded(child: Text(n.$2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: location == n.$1 ? FontWeight.w700 : FontWeight.w400)))],
        ])),
      )))),
    ])));
  }
}

class _Bell extends StatefulWidget {
  const _Bell();
  @override
  State<_Bell> createState() => _BellState();
}

class _BellState extends State<_Bell> with WidgetsBindingObserver {
  int unread = 0;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); api.revision.addListener(load); load(); }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); api.revision.removeListener(load); super.dispose(); }
  /// Quay lại app: đồng bộ thay đổi từ thiết bị khác.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { if (s == AppLifecycleState.resumed && api.signedIn) api.revision.value++; }
  Future<void> load() async {
    if (!api.signedIn) { if (mounted) setState(() => unread = 0); return; }
    try { final n = await api.get('/me/notifications'); if (mounted) setState(() => unread = n['unread']); } catch (_) {}
  }
  @override
  Widget build(BuildContext context) => IconButton(tooltip: 'Thông báo', onPressed: () => context.push('/notifications'), icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_outlined)));
}
