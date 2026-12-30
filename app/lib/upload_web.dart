import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'api.dart';

class PickedVideo {
  PickedVideo(this.file) : name = file.name, size = file.size;
  final web.File file;
  final String name;
  final int size;
}

Future<PickedVideo?> pickVideo() {
  final c = Completer<PickedVideo?>();
  final i = web.HTMLInputElement()..type = 'file'..accept = 'video/*,.mkv';
  i.addEventListener('change', ((web.Event _) => c.complete(i.files!.length > 0 ? PickedVideo(i.files!.item(0)!) : null)).toJS);
  i.addEventListener('cancel', ((web.Event _) => c.complete(null)).toJS);
  i.click();
  return c.future;
}

/// XHR để trình duyệt tự stream file từ đĩa và báo tiến độ.
Future<String> uploadVideo(Api api, PickedVideo v, Map<String, String> fields, void Function(double) progress) async {
  await api.ensureFresh();
  final c = Completer<String>(), x = web.XMLHttpRequest(), f = web.FormData();
  fields.forEach((k, val) => f.append(k, val.toJS));
  f.append('file', v.file, v.name);
  x.open('POST', '${api.base}/videos');
  x.setRequestHeader('authorization', 'Bearer ${api.accessToken}');
  api.gate.forEach((k, v) => x.setRequestHeader(k, v));
  x.upload.addEventListener('progress', ((web.ProgressEvent e) { if (e.lengthComputable) progress(e.loaded / e.total); }).toJS);
  x.addEventListener('load', ((web.Event _) => x.status < 300 ? c.complete(x.responseText) : c.completeError(ApiError(x.status, Api.errorMessage(x.responseText, x.status)))).toJS);
  x.addEventListener('error', ((web.Event _) => c.completeError(ApiError(0, 'Mất kết nối khi tải lên'))).toJS);
  x.send(f);
  return c.future;
}
