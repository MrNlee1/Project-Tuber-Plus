import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const canPickFolder = true;

/// Trình duyệt chỉ cho đọc file trong lượt mở trang này; tải lại trang thì phải chọn lại.
const keepsAccess = false;

class LocalFile {
  LocalFile(this._f) : name = _f.name, size = _f.size;
  final web.File _f;
  final String name;
  final int size;
  String? get path => null;
  String? _url;
  Future<bool> exists() async => true;
  Future<String> url() async => _url ??= web.URL.createObjectURL(_f);
  void release() { if (_url != null) web.URL.revokeObjectURL(_url!); _url = null; }

  Future<Uint8List> read(int at, int n) async => (await _f.slice(at, min(at + n, size)).arrayBuffer().toDart).toDart.asUint8List();

  /// Thu nhỏ ảnh bìa để không làm đầy bộ nhớ trình duyệt.
  Future<String?> shrink(Uint8List image) async {
    try {
      final b = await web.window.createImageBitmap(web.Blob([image.toJS].toJS)).toDart, side = min(b.width, b.height);
      final c = web.HTMLCanvasElement()..width = 200..height = 200;
      (c.getContext('2d') as web.CanvasRenderingContext2D).drawImage(b, (b.width - side) / 2, (b.height - side) / 2, side, side, 0, 0, 200, 200);
      b.close();
      return c.toDataURL('image/jpeg', .7.toJS);
    } catch (_) { return null; }
  }

  /// Đọc thời lượng và chụp một khung hình ngay trên máy. Không gửi gì đi đâu.
  Future<({double? duration, String? thumb, bool audio, bool playable})> probe() async {
    final v = web.HTMLVideoElement()..muted = true..preload = 'auto'..src = await url();
    Future<bool> on(String e, int ms) { final c = Completer<bool>(); void done(bool x) { if (!c.isCompleted) c.complete(x); }
      v.addEventListener(e, ((web.Event _) => done(true)).toJS); v.addEventListener('error', ((web.Event _) => done(false)).toJS); Timer(Duration(milliseconds: ms), () => done(false)); return c.future; }
    try {
      if (!await on('loadedmetadata', 8000)) return (duration: null, thumb: null, audio: false, playable: false);
      final d = v.duration.isFinite ? v.duration : null, audio = v.videoWidth == 0;
      String? thumb;
      if (!audio) {
        final seeked = on('seeked', 4000);
        v.currentTime = d == null ? 0 : (d / 10).clamp(0, 5);
        if (await seeked) {
          final c = web.HTMLCanvasElement()..width = 256..height = (256 * v.videoHeight / v.videoWidth).round();
          (c.getContext('2d') as web.CanvasRenderingContext2D).drawImage(v, 0, 0, c.width, c.height);
          thumb = c.toDataURL('image/jpeg', .6.toJS);
        }
      }
      return (duration: d?.toDouble(), thumb: thumb, audio: audio, playable: true);
    } catch (_) { return (duration: null, thumb: null, audio: false, playable: false); }
    finally { v.removeAttribute('src'); v.load(); }
  }
}

Future<web.FileList?> _pick(String accept, {bool multiple = false, bool folder = false}) {
  final c = Completer<web.FileList?>(), i = web.HTMLInputElement()..type = 'file'..accept = accept..multiple = multiple;
  if (folder) (i as JSObject).setProperty('webkitdirectory'.toJS, true.toJS);
  i.addEventListener('change', ((web.Event _) => c.complete(i.files)).toJS);
  i.addEventListener('cancel', ((web.Event _) => c.complete(null)).toJS);
  i.click();
  return c.future;
}

Future<List<LocalFile>> pickLocal({bool folder = false}) async {
  final f = await _pick('video/*,audio/*,.mkv,.flac', multiple: true, folder: folder);
  return [for (var i = 0; i < (f?.length ?? 0); i++) LocalFile(f!.item(i)!)];
}
LocalFile? openLocal(String? path, String name, int size) => null;

Future<({String name, String text})?> pickSubtitle() async {
  final f = await _pick('.srt,.vtt');
  final x = (f?.length ?? 0) == 0 ? null : f!.item(0);
  return x == null || x.size > 2000000 ? null : (name: x.name, text: (await x.text().toDart).toDart);
}
