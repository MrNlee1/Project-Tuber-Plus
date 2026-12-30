import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart' hide Tags;
import 'package:tuber_plus/tags.dart';

Future<Tags> of(Uint8List b) => readTags((at, n) async => Uint8List.sublistView(b, min(at, b.length), min(at + n, b.length)), b.length);

/// File mẫu do FFmpeg sinh, không phải nhạc của ai.
void main() {
  for (final f in ['mp3', 'v3.mp3', 'flac', 'm4a', 'wav', 'opus', 'ogg']) {
    test('đọc thẻ $f', () async {
      final t = await of(File('test/data/the.$f').readAsBytesSync());
      expect([t.title, t.artist, t.album], ['Đường về nhà', 'Ca sĩ Thử', 'Album Số 1']);
      expect(t.cover != null, const ['mp3', 'v3.mp3', 'flac', 'm4a'].contains(f));
    });
  }
  test('file hỏng, cụt hay ngẫu nhiên: không lỗi, không treo', () async {
    final r = Random(7);
    for (final f in Directory('test/data').listSync().whereType<File>()) {
      final b = f.readAsBytesSync();
      for (var k = 0; k < 120; k++) {
        final c = Uint8List.fromList(b.sublist(0, 1 + r.nextInt(b.length)));
        for (var j = 0; j < 12; j++) { c[r.nextInt(min(c.length, 600))] = r.nextInt(256); }
        await of(c).timeout(const Duration(seconds: 2));
      }
    }
    expect((await of(Uint8List(0))).isEmpty, isTrue);
  });
}
