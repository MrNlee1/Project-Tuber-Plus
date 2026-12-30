import 'dart:async';
import 'dart:js_interop';

@JS('tuberVoice.ok')
external bool _ok();
@JS('tuberVoice.start')
external void _start(String lang, JSFunction onText, JSFunction onEnd);
@JS('tuberVoice.stop')
external void _stop();
@JS('tuberVoice.cancel')
external void _cancel();

/// Trình duyệt: Web Speech API, cài đặt ở web/voice.js.
abstract final class Voice {
  static bool get ok { try { return _ok(); } catch (_) { return false; } }
  static const ownScreen = false;
  static Future<(String text, String error)> listen(void Function(String) onText) {
    final c = Completer<(String, String)>();
    _start('vi-VN', ((JSString t) => onText(t.toDart)).toJS, ((JSString t, JSString e) { if (!c.isCompleted) c.complete((t.toDart, e.toDart)); }).toJS);
    return c.future;
  }
  static void stop() => _stop();
  static void cancel() => _cancel();
}
