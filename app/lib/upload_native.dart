import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'api.dart';

class PickedVideo {
  PickedVideo(this.path, this.name, this.size);
  final String path, name;
  final int size;
}

Future<PickedVideo?> pickVideo() async {
  final f = await FilePicker.pickFile(type: FileType.video);
  final p = f?.path;
  return p == null ? null : PickedVideo(p, f!.name, await File(p).length());
}

Future<String> uploadVideo(Api api, PickedVideo v, Map<String, String> fields, void Function(double) progress) async {
  await api.ensureFresh();
  var sent = 0;
  final r = http.MultipartRequest('POST', Uri.parse('${api.base}/videos'))
    ..headers['authorization'] = 'Bearer ${api.accessToken}'
    ..headers.addAll(api.gate)
    ..fields.addAll(fields)
    ..files.add(http.MultipartFile('file', File(v.path).openRead().map((c) { sent += c.length; progress(sent / v.size); return c; }), v.size, filename: v.name));
  try {
    final res = await r.send();
    final text = utf8.decode(await res.stream.toBytes());
    if (res.statusCode >= 300) throw ApiError(res.statusCode, Api.errorMessage(text, res.statusCode));
    return text;
  } on SocketException {
    throw ApiError(0, 'Mất kết nối khi tải lên');
  }
}
