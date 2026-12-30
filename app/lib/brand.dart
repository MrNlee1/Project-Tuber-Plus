import 'package:flutter/material.dart';

/// Tên và địa chỉ máy chủ nằm ở một chỗ để đổi dễ dàng.
abstract final class Brand {
  static const name = 'TuBer Plus';
  /// API_BASE bắt đầu bằng / (ví dụ /api): dùng chính địa chỉ đang mở, để một link chạy được ở mọi máy và điện thoại.
  static const _api = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8080');
  static final apiBase = _api.startsWith('/') ? '${Uri.base.origin}$_api' : _api;
  static const _web = String.fromEnvironment('WEB_BASE', defaultValue: 'http://localhost:5173');
  /// WEB_BASE=/ : link chia sẻ dùng chính địa chỉ đang mở (Netlify, tên miền riêng).
  static final webBase = _api.startsWith('/') || _web == '/' ? Uri.base.origin : _web;
  static String shareLink(String id) => '$webBase/#/watch/$id';
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final accent = dark ? const Color(0xFF19C6B0) : const Color(0xFF00796B);
  final bg = dark ? const Color(0xFF0E1012) : const Color(0xFFFAFBFB);
  final text = dark ? const Color(0xFFF3F5F6) : const Color(0xFF12181B);
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF19C6B0), brightness: b).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF00201C) : Colors.white,
    tertiary: const Color(0xFFFFB648),
    surface: bg,
    onSurface: text,
    onSurfaceVariant: dark ? const Color(0xFFA5AEB4) : const Color(0xFF566168),
    surfaceContainer: dark ? const Color(0xFF171A1D) : Colors.white,
    surfaceContainerHigh: dark ? const Color(0xFF23282C) : const Color(0xFFE9EDEE),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Roboto',
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(backgroundColor: bg, surfaceTintColor: Colors.transparent),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), side: BorderSide.none, backgroundColor: scheme.surfaceContainerHigh, showCheckmark: false),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        CustomPaint(size: const Size(28, 28), painter: _Mark(Theme.of(context).colorScheme.primary)),
        if (!compact) ...[const SizedBox(width: 8), const Text(Brand.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -.3))],
      ]);
}

/// Dấu cộng bo góc, khoét hình tam giác phát ở giữa.
class _Mark extends CustomPainter {
  _Mark(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, r = Radius.circular(w * .16);
    final plus = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .2, 0, w * .6, w), r)),
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, w * .2, w, w * .6), r)),
    );
    final play = Path()..moveTo(w * .38, w * .28)..lineTo(w * .74, w * .5)..lineTo(w * .38, w * .72)..close();
    c.drawPath(Path.combine(PathOperation.difference, plus, play), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Mark o) => o.color != color;
}
