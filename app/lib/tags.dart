import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Tên bài, ca sĩ, album, ảnh bìa đọc từ chính file, không hỏi máy chủ nào.
class Tags {
  String? title, artist, album;
  Uint8List? cover;
  bool get isEmpty => title == null && artist == null && album == null && cover == null;
}

/// Đọc [n] byte từ vị trí [at]. Có thể trả về ít hơn khi hết file.
typedef ReadAt = Future<Uint8List> Function(int at, int n);
const _maxTag = 8 << 20;

/// File không có thẻ, thẻ hỏng hay định dạng lạ đều trả về rỗng, không báo lỗi.
Future<Tags> readTags(ReadAt read, int size) async {
  final t = Tags();
  try {
    final h = await read(0, 12);
    if (h.length < 12) return t;
    if (_is(h, 0, 'ID3')) { _id3(await read(0, min(_maxTag, 10 + _sync(h, 6))), t); }
    else if (_is(h, 0, 'fLaC')) { await _flac(read, t); }
    else if (_is(h, 4, 'ftyp')) { await _mp4(read, size, t); }
    else if (_is(h, 0, 'RIFF') && _is(h, 8, 'WAVE')) { await _wav(read, size, t); }
    else if (_is(h, 0, 'OggS')) { _ogg(await read(0, 1 << 20), t); }
  } catch (_) {/* thẻ hỏng: dùng phần đã đọc được */}
  return t;
}

bool _is(Uint8List b, int at, String s) { if (at + s.length > b.length) return false; for (var i = 0; i < s.length; i++) { if (b[at + i] != s.codeUnitAt(i)) return false; } return true; }
int _be(Uint8List b, int at, [int n = 4]) { var v = 0; for (var i = 0; i < n; i++) { v = v * 256 + b[at + i]; } return v; }
int _le(Uint8List b, int at) => b[at] | b[at + 1] << 8 | b[at + 2] << 16 | b[at + 3] << 24;
int _sync(Uint8List b, int at) => (b[at] & 127) << 21 | (b[at + 1] & 127) << 14 | (b[at + 2] & 127) << 7 | b[at + 3] & 127;
String? _clean(String s) { final x = s.split('\u0000').where((p) => p.trim().isNotEmpty).join(', ').trim(); return x.isEmpty ? null : x.length > 300 ? x.substring(0, 300) : x; }
bool _picture(Uint8List b) => b.length > 8 && (b[0] == 0xff && b[1] == 0xd8 || b[0] == 0x89 && _is(b, 1, 'PNG'));

String _text(int enc, Uint8List b) {
  if (enc == 0) return latin1.decode(b);
  if (enc == 3) return utf8.decode(b, allowMalformed: true);
  var i = 0, big = enc == 2;
  final out = <int>[];
  for (; i + 1 < b.length; i += 2) {
    if (b[i] == 0xff && b[i + 1] == 0xfe) { big = false; continue; } // mỗi giá trị có thể có dấu thứ tự byte riêng
    if (b[i] == 0xfe && b[i + 1] == 0xff) { big = true; continue; }
    out.add(big ? b[i] << 8 | b[i + 1] : b[i + 1] << 8 | b[i]);
  }
  return String.fromCharCodes(out);
}
Uint8List _unsync(Uint8List b) { final o = BytesBuilder(copy: false); var from = 0; for (var i = 0; i + 1 < b.length; i++) { if (b[i] == 0xff && b[i + 1] == 0) { o.add(Uint8List.sublistView(b, from, i + 1)); from = i + 2; i++; } } o.add(Uint8List.sublistView(b, min(from, b.length))); return o.toBytes(); }

void _id3(Uint8List b, Tags t) {
  final v = b[3], flags = b[5];
  var d = Uint8List.sublistView(b, 10);
  if (flags & 0x80 != 0 && v < 4) d = _unsync(d);
  var i = flags & 0x40 == 0 || v == 2 ? 0 : v == 4 ? _sync(d, 0) : 4 + _be(d, 0);
  final head = v == 2 ? 6 : 10, idLen = v == 2 ? 3 : 4;
  while (i + head < d.length && d[i] != 0) {
    final id = latin1.decode(Uint8List.sublistView(d, i, i + idLen)), n = v == 2 ? _be(d, i + 3, 3) : v == 4 ? _sync(d, i + 4) : _be(d, i + 4), ff = v == 2 ? 0 : d[i + 9];
    i += head;
    if (n <= 0 || i + n > d.length) break;
    var f = Uint8List.sublistView(d, i, i + n);
    i += n;
    if (v == 4) { if (ff & 0x0c != 0) continue; if (ff & 1 != 0) f = Uint8List.sublistView(f, 4); if (ff & 2 != 0) f = _unsync(f); } else if (ff & 0xc0 != 0) { continue; } // nén hoặc mã hóa: bỏ qua
    if (f.length < 2) continue;
    switch (id) {
      case 'TIT2' || 'TT2': t.title = _clean(_text(f[0], Uint8List.sublistView(f, 1)));
      case 'TPE1' || 'TP1': t.artist = _clean(_text(f[0], Uint8List.sublistView(f, 1)));
      case 'TALB' || 'TAL': t.album = _clean(_text(f[0], Uint8List.sublistView(f, 1)));
      case 'APIC' || 'PIC':
        var p = 1;
        if (v == 2) { p = 4; } else { while (f[p] != 0) { p++; } p++; }
        final kind = f[p++];
        if (f[0] == 1 || f[0] == 2) { while (f[p] != 0 || f[p + 1] != 0) { p += 2; } p += 2; } else { while (f[p] != 0) { p++; } p++; }
        final img = Uint8List.sublistView(f, p);
        if (_picture(img) && (t.cover == null || kind == 3)) t.cover = img; // 3: bìa trước
    }
  }
}

void _vorbis(Uint8List b, int i, Tags t) {
  i += 4 + _le(b, i);
  var n = _le(b, i);
  i += 4;
  for (; n > 0 && i + 4 <= b.length; n--) {
    final len = _le(b, i);
    i += 4;
    if (len < 0 || i + len > b.length) return;
    final raw = Uint8List.sublistView(b, i, i + len), eq = raw.indexOf(61);
    i += len;
    if (eq < 1) continue;
    final value = Uint8List.sublistView(raw, eq + 1);
    String? s() => _clean(utf8.decode(value, allowMalformed: true));
    switch (latin1.decode(Uint8List.sublistView(raw, 0, eq)).toUpperCase()) {
      case 'TITLE': t.title ??= s();
      case 'ARTIST': final a = s(); if (a != null) t.artist = t.artist == null ? a : '${t.artist}, $a';
      case 'ALBUM': t.album ??= s();
      case 'METADATA_BLOCK_PICTURE': _flacPicture(base64.decode(base64.normalize(latin1.decode(value))), t);
    }
  }
}
void _flacPicture(Uint8List b, Tags t) { var i = 4; i += 4 + _be(b, i); i += 4 + _be(b, i) + 16; final n = _be(b, i), img = Uint8List.sublistView(b, i + 4, i + 4 + n); if (_picture(img) && (t.cover == null || _be(b, 0) == 3)) t.cover = img; }

Future<void> _flac(ReadAt read, Tags t) async {
  var at = 4;
  for (var k = 0; k < 64; k++) {
    final h = await read(at, 4);
    if (h.length < 4) return;
    final n = _be(h, 1, 3), type = h[0] & 127;
    if ((type == 4 || type == 6) && n <= _maxTag) { final b = await read(at + 4, n); type == 4 ? _vorbis(b, 0, t) : _flacPicture(b, t); }
    if (h[0] & 128 != 0) return;
    at += 4 + n;
  }
}

/// Ghép các trang Ogg của luồng đầu tiên rồi đọc gói thứ hai (gói chú thích).
void _ogg(Uint8List b, Tags t) {
  final body = BytesBuilder(copy: false);
  final serial = _le(b, 14);
  var i = 0, packets = 0;
  while (i + 27 <= b.length && _is(b, i, 'OggS') && packets < 2) {
    final segs = b[i + 26], mine = _le(b, i + 14) == serial;
    var p = i + 27 + segs;
    for (var s = 0; s < segs; s++) {
      final n = b[i + 27 + s];
      if (mine && packets == 1) body.add(Uint8List.sublistView(b, min(p, b.length), min(p + n, b.length)));
      p += n;
      if (mine && n < 255 && ++packets == 2) break;
    }
    i = i + 27 + segs + [for (var s = 0; s < segs; s++) b[i + 27 + s]].fold(0, (a, x) => a + x);
  }
  final c = body.toBytes();
  if (_is(c, 0, 'OpusTags')) { _vorbis(c, 8, t); } else if (_is(c, 1, 'vorbis')) { _vorbis(c, 7, t); }
}

Future<void> _wav(ReadAt read, int size, Tags t) async {
  var at = 12;
  for (var k = 0; k < 64 && at + 8 <= size; k++) {
    final h = await read(at, 8);
    if (h.length < 8) return;
    final n = _le(h, 4) & 0xffffffff;
    if (n <= _maxTag && (_is(h, 0, 'id3 ') || _is(h, 0, 'ID3 '))) { _id3(await read(at + 8, n), t); }
    else if (n <= _maxTag && _is(h, 0, 'LIST')) {
      final b = await read(at + 8, n);
      if (_is(b, 0, 'INFO')) {
        for (var i = 4; i + 8 <= b.length;) {
          final len = _le(b, i + 4);
          if (len < 0 || i + 8 + len > b.length) break;
          final s = _clean(utf8.decode(Uint8List.sublistView(b, i + 8, i + 8 + len), allowMalformed: true));
          if (_is(b, i, 'INAM')) { t.title ??= s; } else if (_is(b, i, 'IART')) { t.artist ??= s; } else if (_is(b, i, 'IPRD')) { t.album ??= s; }
          i += 8 + len + (len & 1);
        }
      }
    }
    at += 8 + n + (n & 1);
  }
}

Future<void> _mp4(ReadAt read, int size, Tags t) async {
  var at = 0;
  for (var k = 0; k < 64 && at + 8 <= size; k++) {
    final h = await read(at, 16);
    if (h.length < 8) return;
    var n = _be(h, 0);
    if (n == 1) n = _be(h, 8, 8);
    if (n == 0) n = size - at;
    if (n < 8) return;
    if (_is(h, 4, 'moov')) { if (n <= _maxTag * 4) _box(await read(at, n), 8, n, t); return; }
    at += n;
  }
}
void _box(Uint8List b, int from, int to, Tags t) {
  for (var i = from; i + 8 <= min(to, b.length);) {
    final n = _be(b, i);
    if (n < 8 || i + n > b.length) return;
    if (_is(b, i + 4, 'udta') || _is(b, i + 4, 'ilst')) { _box(b, i + 8, i + n, t); }
    else if (_is(b, i + 4, 'meta')) { _box(b, i + 12, i + n, t); }
    else if (_is(b, i + 12, 'data') && n > 24) {
      final d = Uint8List.sublistView(b, i + 24, min(i + 8 + _be(b, i + 8), i + n));
      String? s() => _clean(utf8.decode(d, allowMalformed: true));
      if (_is(b, i + 4, '\u00a9nam')) { t.title = s(); } else if (_is(b, i + 4, '\u00a9ART')) { t.artist = s(); } else if (_is(b, i + 4, '\u00a9alb')) { t.album = s(); } else if (_is(b, i + 4, 'covr') && _picture(d)) { t.cover = d; }
    }
    i += n;
  }
}
