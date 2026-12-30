import 'dart:convert';
import 'dart:js_interop';

@JS('tuberFloat')
external _F? get _f;
extension type _F._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise open(String id, double t, bool muted, JSFunction onMessage, JSFunction onClose);
  external void send(String cmd, JSAny? a, JSAny? b);
  external void close();
  external bool full();
}

/// Cửa sổ nổi luôn ở trên của trình duyệt (web/float.js). Chỉ mở được khi người dùng bấm nút.
abstract final class Float {
  static bool get ok => _f?.ok ?? false;
  static Future<void> open(String id, double t, bool muted, void Function(Map<String, dynamic>) onMessage, void Function() onClose) async =>
      _f!.open(id, t, muted, ((String s) => onMessage(jsonDecode(s))).toJS, (() => onClose()).toJS).toDart;
  static void send(String cmd, [Object? a, Object? b]) => _f?.send(cmd, a?.jsify(), b?.jsify());
  static void close() => _f?.close();
  /// Phóng to khung YouTube trong trang. false: trình duyệt không hỗ trợ.
  static bool full() => _f?.full() ?? false;
}
