import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../install.dart';

/// Tăng khi trình duyệt sẵn sàng cài hoặc vừa cài xong.
final _changed = ValueNotifier(0);
final _hidden = ValueNotifier(true);
Future<void> loadInstall() async { Install.onChange(() => _changed.value++); _hidden.value = await api.store.read('installHint') == 'off'; }
void _hide() { _hidden.value = true; api.store.write('installHint', 'off').ignore(); }

List<String> installSteps(String kind) => switch (kind) {
      'app' => const ['Bạn đang mở link trong Zalo, Messenger hoặc ứng dụng tương tự, ở đây không cài được.', 'Bấm nút ⋮ hoặc ⋯ ở góc màn hình.', 'Chọn "Mở bằng trình duyệt" (Chrome hoặc Safari), rồi bấm Cài ứng dụng lần nữa.'],
      'ios' => const ['Mở link này bằng Safari.', 'Bấm nút Chia sẻ (ô vuông có mũi tên lên). Nếu không thấy, bấm ⋯ trước.', 'Kéo xuống, chọn "Thêm vào MH chính" (Add to Home Screen).', 'Bật "Mở dưới dạng ứng dụng web" nếu có, rồi bấm Thêm.'],
      'android' => const ['Mở link này bằng Chrome.', 'Bấm nút ⋮ ở góc trên bên phải.', 'Chọn "Thêm vào màn hình chính", rồi chọn "Cài đặt".'],
      _ => const ['Dùng Chrome hoặc Edge.', 'Bấm biểu tượng cài đặt ở cuối thanh địa chỉ, hoặc mở menu và chọn "Cài đặt TuBer Plus".'],
    };

Future<void> installApp(BuildContext context) async {
  if (Install.ready) { if (await Install.run()) notice('Đang cài TuBer Plus. Biểu tượng sẽ có ở màn hình chính.'); return; }
  final kind = Install.kind, apk = kind == 'android' ? await Install.apk() : null;
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (c) => AlertDialog(
    title: const Text('Cài TuBer Plus'),
    content: SizedBox(width: 380, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
      for (final (i, t) in installSteps(kind).indexed) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))), const SizedBox(width: 12), Expanded(child: Text(t))]),
      if (apk != null) ...[const Divider(), const Text('Hoặc cài bản Android (file APK): nghe nhạc nền ổn định hơn khi tắt màn hình. Android sẽ hỏi cho phép cài từ nguồn này.'), OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse(apk)), icon: const Icon(Icons.android), label: const Text('Tải file APK'))],
    ]))),
    actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Đã hiểu'))],
  ));
}

/// Dòng "Cài ứng dụng" ở Cá nhân và Cài đặt. Ẩn khi đã cài.
class InstallTile extends StatelessWidget {
  const InstallTile({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: _changed, builder: (context, _, _) => !Install.offered ? const SizedBox.shrink() : ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.install_mobile), title: const Text('Cài ứng dụng'), subtitle: const Text('Mở từ màn hình chính như ứng dụng thường'), trailing: const Icon(Icons.chevron_right), onTap: () => installApp(context)));
}

/// Lời mời cài trên điện thoại, chỉ hiện ở trang chủ cho tới khi người dùng bấm tắt.
class InstallHint extends StatelessWidget {
  const InstallHint({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([_changed, _hidden]), builder: (context, _) {
        if (_hidden.value || !Install.offered || Install.kind == 'desktop') return const SizedBox.shrink();
        final s = Theme.of(context).colorScheme;
        return Material(color: s.surfaceContainerHigh, child: Padding(padding: const EdgeInsets.fromLTRB(16, 2, 4, 2), child: Row(children: [
          Icon(Icons.install_mobile, size: 20, color: s.primary), const SizedBox(width: 12),
          const Expanded(child: Text('Dùng như một ứng dụng', maxLines: 1, overflow: TextOverflow.ellipsis)),
          TextButton(onPressed: () => installApp(context), child: const Text('Cài ứng dụng')),
          IconButton(tooltip: 'Ẩn lời mời cài', onPressed: _hide, icon: const Icon(Icons.close, size: 18)),
        ])));
      });
}
