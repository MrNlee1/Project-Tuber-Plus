import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_helpers.dart';

// Lỗi tràn layout tự làm test thất bại.
void main() {
  const name = 'siêu rộng 2560';
  for (final r in routes) {
    testWidgets('$name: $r dựng được, không tràn', (t) async { await start(t, r, sizes[name]!); expect(find.byType(Scaffold), findsWidgets); await finish(t); });
  }
}
