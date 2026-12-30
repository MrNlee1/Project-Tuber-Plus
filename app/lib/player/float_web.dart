import 'dart:convert';
import 'dart:js_interop';

@JS('tuberFloat')
external _F? get _f;
extension type _F._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise open(String id, double t, JSFunction onMessage, JSFunction onClose);
  external void send(String cmd, JSAny? a, JSAny? b);
  external void close();
}

/// Cửa sổ nổi luôn ở trên của trình duyệt (web/float.js). Chỉ mở được khi người dùng bấm nút.
abstract final class Float {
  static bool get ok => _f?.ok ?? false;
  static Future<void> open(String id, double t, void Function(Map<String, dynamic>) onMessage, void Function() onClose) async =>
      _f!.open(id, t, ((String s) => onMessage(jsonDecode(s))).toJS, (() => onClose()).toJS).toDart;
  static void send(String cmd, [Object? a, Object? b]) => _f?.send(cmd, a?.jsify(), b?.jsify());
  static void close() => _f?.close();
}
