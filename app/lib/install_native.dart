/// Bản cài sẵn: không có gì để cài thêm.
abstract final class Install {
  static bool get offered => false;
  static bool get ready => false;
  static String get kind => 'native';
  static Future<bool> run() async => false;
  static Future<String?> apk() async => null;
  static void onChange(void Function() f) {}
}
