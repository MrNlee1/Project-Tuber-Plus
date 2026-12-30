import 'package:flutter/material.dart';

import '../app_state.dart';

/// Chỗ đặt khung YouTube. Trang và Mini Player chỉ đặt [StageAnchor]; khung thật nằm cố định trong [StageHost]
/// ở khung ứng dụng và di chuyển theo, vì dời iframe trong DOM sẽ làm video tải lại từ đầu.
class _Stage extends ChangeNotifier {
  Object? owner;
  Rect? rect;
  RenderBox? host;
  void report(Object who, RenderBox box) {
    final h = host;
    if (owner != who || h == null || !h.attached || !box.attached || !box.hasSize) return;
    final r = box.localToGlobal(Offset.zero, ancestor: h) & box.size;
    if (r != rect) { rect = r; notifyListeners(); }
  }
}
final _stage = _Stage();

class StageAnchor extends StatefulWidget {
  const StageAnchor({super.key});
  @override
  State<StageAnchor> createState() => _StageAnchorState();
}

class _StageAnchorState extends State<StageAnchor> {
  @override
  void initState() { super.initState(); _stage.owner = this; WidgetsBinding.instance.addPostFrameCallback(_track); }
  @override
  void dispose() { if (_stage.owner == this) _stage.owner = null; super.dispose(); }
  void _track(Duration _) {
    if (!mounted) return;
    _stage.owner ??= this;
    final b = context.findRenderObject();
    if (b is RenderBox) _stage.report(this, b);
    WidgetsBinding.instance.addPostFrameCallback(_track); // chạy sau mỗi khung hình có sẵn, không tự tạo khung hình mới
  }
  @override
  Widget build(BuildContext context) => ColoredBox(color: Colors.black, child: SizedBox.expand(child: ListenableBuilder(listenable: player, builder: (_, _) => player.yt?.floating ?? false
      ? const Center(child: Text('Đang phát ở cửa sổ nổi', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70))) : const SizedBox.expand())));
}

class StageHost extends StatefulWidget {
  const StageHost({super.key, required this.child});
  final Widget child;
  @override
  State<StageHost> createState() => _StageHostState();
}

class _StageHostState extends State<StageHost> {
  final _box = GlobalKey();
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback(_attach); }
  void _attach(Duration _) {
    if (!mounted) return;
    _stage.host = _box.currentContext?.findRenderObject() as RenderBox?;
    WidgetsBinding.instance.addPostFrameCallback(_attach);
  }
  @override
  Widget build(BuildContext context) => Stack(key: _box, fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
        widget.child,
        ListenableBuilder(listenable: Listenable.merge([player, _stage]), builder: (_, _) {
          final r = _stage.rect, yt = player.yt;
          if (yt == null || !yt.loaded || r == null || r.isEmpty) return const Positioned(left: 0, top: 0, width: 0, height: 0, child: SizedBox());
          return Positioned.fromRect(rect: yt.floating ? r.translate(-20000, 0) : r, // đang ở cửa sổ nổi: cất khung ra ngoài, không gỡ để khỏi tải lại
              child: KeyedSubtree(key: const ValueKey('youtube'), child: yt.view(BoxFit.contain)));
        }),
      ]);
}
