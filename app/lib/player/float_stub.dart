/// Cửa sổ nổi cho YouTube chỉ có trên trình duyệt máy tính.
abstract final class Float {
  static bool get ok => false;
  static Future<void> open(String id, double t, bool muted, void Function(Map<String, dynamic>) onMessage, void Function() onClose) async {}
  static void send(String cmd, [Object? a, Object? b]) {}
  static void close() {}
  static bool full() => false;
}
