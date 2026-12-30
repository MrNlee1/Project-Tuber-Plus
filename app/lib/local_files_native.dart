import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

final canPickFolder = Platform.isWindows || Platform.isMacOS;

/// Lưu đường dẫn nên mở lại app vẫn phát được. Trên Android file nằm trong bộ nhớ đệm của bộ chọn file và có thể bị hệ thống dọn.
const keepsAccess = true;

class LocalFile {
  LocalFile(this.path, this.name, this.size);
  final String path, name;
  final int size;
  Future<bool> exists() => File(path).exists();
  Future<String> url() async => path;
  void release() {}
  Future<Uint8List> read(int at, int n) async { final f = await File(path).open(); try { await f.setPosition(at); return await f.read(n); } finally { await f.close(); } }
  /// Ảnh bìa mới có trên web.
  Future<String?> shrink(Uint8List image) async => null;
  /// Thời lượng được ghi lại khi phát lần đầu.
  Future<({double? duration, String? thumb, bool audio, bool playable})> probe() async => (duration: null, thumb: null, audio: RegExp(r'\.(mp3|aac|m4a|wav|flac|ogg|opus)$', caseSensitive: false).hasMatch(name), playable: true);
}

String _name(String p) => p.split(RegExp(r'[\\/]')).last;
final _media = RegExp(r'\.(mp4|m4v|mov|mkv|webm|mp3|aac|m4a|wav|flac|ogg|opus)$', caseSensitive: false);

Future<List<LocalFile>> pickLocal({bool folder = false}) async {
  final paths = <String>[];
  if (folder) {
    final d = await FilePicker.getDirectoryPath();
    if (d != null) await for (final f in Directory(d).list()) { if (f is File && _media.hasMatch(f.path)) paths.add(f.path); }
  } else {
    final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['mp4', 'm4v', 'mov', 'mkv', 'webm', 'mp3', 'aac', 'm4a', 'wav', 'flac', 'ogg', 'opus']);
    paths.addAll([for (final f in r) ?f.path]);
  }
  return [for (final p in paths) LocalFile(p, _name(p), await File(p).length())];
}
LocalFile? openLocal(String? path, String name, int size) => path == null ? null : LocalFile(path, name, size);

Future<({String name, String text})?> pickSubtitle() async {
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['srt', 'vtt']);
  final p = f?.path;
  if (p == null || await File(p).length() > 2000000) return null;
  return (name: f!.name, text: await File(p).readAsString());
}
