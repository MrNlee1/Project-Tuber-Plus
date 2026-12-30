import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('tuberInstall')
external _Install? get _i;
extension type _Install._(JSObject _) implements JSObject {
  external bool get standalone;
  external bool get ready;
  external String get kind;
  external JSPromise<JSBoolean> run();
  external set change(JSFunction f);
}

/// Cài web như ứng dụng, xem web/install.js.
abstract final class Install {
  static bool get offered => _i != null && !_i!.standalone;
  static bool get ready => _i?.ready ?? false;
  static String get kind => _i?.kind ?? 'desktop';
  static Future<bool> run() async => _i == null ? false : (await _i!.run().toDart).toDart;
  static void onChange(void Function() f) => _i?.change = f.toJS;

  /// File cài Android đặt cạnh trang web (deploy/chia-se.mjs). Null khi máy chủ không có.
  static Future<String?> apk() async {
    final u = '${Uri.base.origin}/TuBer-Plus.apk';
    try { final r = await web.window.fetch(u.toJS, web.RequestInit(method: 'HEAD')).toDart; return r.ok && (r.headers.get('content-type') ?? '').contains('android') ? u : null; } catch (_) { return null; }
  }
}
