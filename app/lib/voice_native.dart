import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android: màn hình nhận giọng nói của hệ thống, tự có giao diện riêng nên ứng dụng không cần quyền micro.
abstract final class Voice {
  static bool get ok => defaultTargetPlatform == TargetPlatform.android;
  /// true: hệ điều hành tự hiện màn hình nghe.
  static const ownScreen = true;
  static const _ch = MethodChannel('tuber/voice');
  static Future<(String text, String error)> listen(void Function(String) onText) async {
    try { return (await _ch.invokeMethod<String>('listen', {'lang': 'vi-VN'}) ?? '', ''); } on PlatformException catch (e) { return ('', e.code); } on MissingPluginException { return ('', 'unsupported'); }
  }
  static void stop() {}
  static void cancel() {}
}
