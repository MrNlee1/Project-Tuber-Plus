import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Rời trang phát, video chạy tiếp ở khung nhỏ.
void minimize(BuildContext context) => context.canPop() ? context.pop() : context.go('/');

/// Điện thoại: vuốt trang phát xuống để thu nhỏ. Vuốt được ở dải trên cùng, trên video trong kho, trên thanh nút,
/// và ở nội dung bên dưới khi đã cuộn lên đầu. Khung YouTube tự nhận mọi thao tác chạm bên trong nó.
class SwipeDown extends StatefulWidget {
  const SwipeDown({super.key, required this.child});
  final Widget child;
  static SwipeDownState? of(BuildContext c) => c.findAncestorStateOfType<SwipeDownState>();
  @override
  State<SwipeDown> createState() => SwipeDownState();
}

class SwipeDownState extends State<SwipeDown> {
  final _dy = ValueNotifier(0.0);
  bool _gone = false;
  @override
  void dispose() { _dy.dispose(); super.dispose(); }
  void move(double d) { if (!_gone) _dy.value = (_dy.value + d).clamp(0.0, 600.0); }
  void end(double speed) {
    if (_gone) return;
    if (_dy.value > 110 || _dy.value > 24 && speed > 700) { _gone = true; minimize(context); } else { _dy.value = 0; }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) { move(-n.overscroll); }
    else if (n is ScrollUpdateNotification && n.dragDetails != null && _dy.value > 0) { move(-(n.scrollDelta ?? 0)); }
    else if (n is ScrollEndNotification && _dy.value > 0) { end(n.dragDetails?.primaryVelocity ?? 0); }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(onNotification: _onScroll, child: ValueListenableBuilder(valueListenable: _dy, child: Column(children: [
        SwipeArea(child: Semantics(button: true, label: 'Thu nhỏ video', child: InkWell(onTap: () => minimize(context), child: SizedBox(height: 26, width: double.infinity, child: ExcludeSemantics(child: Icon(Icons.keyboard_arrow_down, size: 24, color: Theme.of(context).colorScheme.onSurfaceVariant)))))),
        Expanded(child: widget.child),
      ]), builder: (_, y, child) => Transform.translate(offset: Offset(0, y), child: child)));
}

/// Vùng kéo được của [SwipeDown]. Ngoài SwipeDown thì không làm gì.
class SwipeArea extends StatelessWidget {
  const SwipeArea({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SwipeDown.of(context) == null ? child : GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (d) => SwipeDown.of(context)?.move(d.delta.dy), onVerticalDragEnd: (d) => SwipeDown.of(context)?.end(d.primaryVelocity ?? 0), onVerticalDragCancel: () => SwipeDown.of(context)?.end(0),
      child: child);
}
