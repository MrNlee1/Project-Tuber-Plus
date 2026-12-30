import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tuber_plus/api.dart';

class _Mem implements KeyStore {
  final m = <String, String?>{};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String? v) async => m[k] = v;
}

void main() {
  test('mã trong link được gửi kèm mọi yêu cầu, nhớ cho lần mở sau, bỏ qua mã lạ', () async {
    final sent = <String?>[], store = _Mem();
    Api make() => Api(client: MockClient((r) async { sent.add(r.headers['x-ma']); return http.Response('{}', 200); }), store: store, base: 'http://x/api');
    final a = make(); await a.get('/feed');
    await a.loadCode(Uri.parse('https://web/?ma=Abc_123-xyz#/')); await a.get('/feed');
    final b = make(); await b.loadCode(Uri.parse('https://web/')); await b.get('/feed');
    await b.loadCode(Uri.parse('https://web/?ma=%0Ax')); await b.get('/feed');
    expect(sent, [null, 'Abc_123-xyz', 'Abc_123-xyz', 'Abc_123-xyz']);
  });
}
