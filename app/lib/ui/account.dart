import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import '../brand.dart';
import 'search.dart';
import 'local.dart';
import '../models.dart';
import '../up_next.dart';
import '../upload.dart';
import 'pages.dart';
import 'install_app.dart';
import 'widgets.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final name = TextEditingController(), email = TextEditingController(), pw = TextEditingController(), form = GlobalKey<FormState>();
  bool create = false, busy = false;
  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    final ok = await guard(context, () => create ? api.register(name.text.trim(), email.text.trim(), pw.text) : api.login(email.text.trim(), pw.text));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) context.canPop() ? context.pop() : context.go('/');
  }
  @override
  Widget build(BuildContext context) => Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: AutofillGroup(child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Center(child: Logo()),
        const SizedBox(height: 24),
        Text(create ? 'Tạo tài khoản' : 'Đăng nhập', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (create) TextFormField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Tên hiển thị'), validator: (v) => v!.trim().length < 2 ? 'Tối thiểu 2 ký tự' : null),
        TextFormField(controller: email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email'), validator: (v) => v!.contains('@') ? null : 'Email chưa đúng'),
        const SizedBox(height: 12),
        TextFormField(controller: pw, obscureText: true, autofillHints: [create ? AutofillHints.newPassword : AutofillHints.password], decoration: InputDecoration(labelText: 'Mật khẩu', helperText: create ? 'Tối thiểu 10 ký tự' : null), validator: (v) => create && v!.length < 10 ? 'Tối thiểu 10 ký tự' : v!.isEmpty ? 'Nhập mật khẩu' : null, onFieldSubmitted: (_) => submit()),
        const SizedBox(height: 20),
        FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Đang gửi...' : create ? 'Tạo tài khoản' : 'Đăng nhập')),
        TextButton(onPressed: () => setState(() => create = !create), child: Text(create ? 'Đã có tài khoản? Đăng nhập' : 'Chưa có tài khoản? Đăng ký')),
      ]))))));
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([api, themeMode, autoNext]), builder: (context, _) {
        final me = api.me;
        Future<void> set(Json d) => guard(context, () async { await api.patch('/me', d); await api.loadMe(); });
        Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 4), child: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)));
        const pad = EdgeInsets.symmetric(horizontal: 24);
        return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          const PageTitle('Cài đặt'),
          head('Giao diện'),
          Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 4), child: Align(alignment: Alignment.centerLeft, child: SegmentedButton<ThemeMode>(showSelectedIcon: false, segments: const [ButtonSegment(value: ThemeMode.system, label: Text('Theo hệ thống')), ButtonSegment(value: ThemeMode.light, label: Text('Sáng')), ButtonSegment(value: ThemeMode.dark, label: Text('Tối'))], selected: {themeMode.value}, onSelectionChanged: (s) => setTheme(s.first)))),
          head('Phát video'),
          SwitchListTile(contentPadding: pad, title: const Text('Tự động chuyển tiếp video'), subtitle: const Text('Hết hàng đợi thì phát video liên quan; không có thì dừng'), value: autoNext.value, onChanged: setAutoNext),
          ListTile(contentPadding: pad, title: const Text('Phụ đề'), subtitle: Text('Tắt sẵn ở mọi video.${player.subLang == null ? '' : ' Khi bật, ưu tiên ngôn ngữ: ${player.subLang}.'} Phụ đề của YouTube chỉnh trong trình phát YouTube.')),
          const InstallTile(),
          head('Dữ liệu trên máy này'),
          ListTile(contentPadding: pad, title: const Text('Bộ nhớ và dữ liệu đã lưu'), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/storage')),
          if (me == null) ListTile(contentPadding: pad, title: const Text('Đăng nhập để chỉnh đề xuất và quyền riêng tư'), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/login')) else ...[
            head('Đề xuất'),
            SwitchListTile(contentPadding: pad, title: const Text('Cá nhân hóa đề xuất'), subtitle: const Text('Tắt để chỉ thấy video mới và phổ biến'), value: me['personalization'], onChanged: (v) => set({'personalization': v})),
            Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 8), child: Loader<List>(live: false, load: categories, builder: (_, cs, _) => Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cs) FilterChip(label: Text(c['name']), selected: (me['interests'] as List).contains(c['slug']), onSelected: (on) => set({'interests': [for (final x in me['interests']) if (x != c['slug']) x, if (on) c['slug']]}))]))),
            ListTile(contentPadding: pad, title: const Text('Đặt lại đề xuất'), subtitle: const Text('Bỏ qua mọi tín hiệu cũ, giữ nguyên lịch sử và video yêu thích'), onTap: () async { if (await confirm(context, 'Đặt lại đề xuất?', 'Sở thích đã chọn cũng được bỏ.', 'Đặt lại') && context.mounted && await guard(context, () async { await api.post('/me/recommendations/reset'); await api.loadMe(); }) && context.mounted) { api.revision.value++; toast(context, 'Đã đặt lại đề xuất'); } }),
            head('Quyền riêng tư'),
            SwitchListTile(contentPadding: pad, title: const Text('Lưu lịch sử xem'), subtitle: const Text('Cần bật để dùng Xem tiếp trên nhiều thiết bị'), value: me['saveHistory'], onChanged: (v) => set({'saveHistory': v})),
            head('Tài khoản'),
            const SyncStatus(),
            ListTile(contentPadding: pad, title: const Text('Thiết bị đang đăng nhập'), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/devices')),
            ListTile(contentPadding: pad, title: const Text('Tên kênh'), subtitle: Text(me['name']), trailing: const Icon(Icons.edit_outlined), onTap: () async { final t = await askText(context, 'Đổi tên kênh', label: 'Tên mới'); if (t != null && t.trim().isNotEmpty) await set({'name': t.trim()}); }),
            ListTile(contentPadding: pad, title: const Text('Đăng xuất'), subtitle: Text(me['email']), leading: const Icon(Icons.logout), onTap: () => signOut(context)),
            ListTile(contentPadding: pad, title: Text('Xóa tài khoản', style: TextStyle(color: Theme.of(context).colorScheme.error)), leading: Icon(Icons.delete_forever_outlined, color: Theme.of(context).colorScheme.error), subtitle: const Text('Xóa vĩnh viễn tài khoản, kênh và toàn bộ video'), onTap: () async { final p = await askText(context, 'Xóa vĩnh viễn tài khoản?', label: 'Nhập mật khẩu để xác nhận', yes: 'Xóa vĩnh viễn', obscure: true); if (p != null && p.isNotEmpty && context.mounted && await guard(context, () => api.deleteAccount(p)) && context.mounted) context.go('/'); }),
          ],
          head('Giới thiệu'),
          const ListTile(contentPadding: pad, title: Text('${Brand.name} 0.1.0'), subtitle: Text('Sản phẩm độc lập, không liên kết với YouTube hay Google. Ứng dụng không có quảng cáo hay theo dõi quảng cáo. Trình phát YouTube nhúng do YouTube kiểm soát và có thể hiện quảng cáo của họ.')),
          ListTile(contentPadding: pad, title: const Text('Giấy phép mã nguồn mở'), onTap: () => showLicensePage(context: context, applicationName: Brand.name)),
        ]);
      });
}

Future<void> signOut(BuildContext context) async {
  final n = sync.waiting;
  if (n > 0) await sync.flush();
  if (!context.mounted) return;
  if (sync.waiting > 0 && !await confirm(context, 'Còn ${sync.waiting} thay đổi chưa đồng bộ', 'Chúng được giữ trên máy này và sẽ được gửi khi bạn đăng nhập lại đúng tài khoản này.', 'Vẫn đăng xuất')) return;
  await api.logout();
}

/// Trạng thái đồng bộ: đang chờ, đang gửi, đã xong, bị lỗi.
class SyncStatus extends StatelessWidget {
  const SyncStatus({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([sync, api]), builder: (context, _) {
        final bad = sync.failed, wait = sync.waiting;
        if (!api.signedIn) return const SizedBox.shrink();
        final t = sync.lastSync;
        return ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), dense: true,
          leading: Icon(bad.isNotEmpty ? Icons.sync_problem : wait > 0 ? Icons.sync : Icons.cloud_done_outlined),
          title: Text(bad.isNotEmpty ? '${bad.length} thay đổi không đồng bộ được' : sync.busy ? 'Đang đồng bộ $wait thay đổi' : wait > 0 ? '$wait thay đổi chờ có mạng để đồng bộ' : 'Đã đồng bộ'),
          subtitle: bad.isNotEmpty ? Text(bad.first.error ?? '') : t != null ? Text('Lần gần nhất ${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}') : null,
          trailing: bad.isNotEmpty ? Row(mainAxisSize: MainAxisSize.min, children: [TextButton(onPressed: sync.retryFailed, child: const Text('Thử lại')), TextButton(onPressed: () async { if (await confirm(context, 'Bỏ các thay đổi lỗi?', 'Những thay đổi này sẽ không được gửi lên máy chủ.', 'Bỏ')) sync.discardFailed(); }, child: const Text('Bỏ'))]) : wait > 0 && !sync.busy ? TextButton(onPressed: sync.flush, child: const Text('Đồng bộ ngay')) : null);
      });
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: api, builder: (context, _) {
        final me = api.me;
        ListTile go(String path, String text, IconData icon) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: Icon(icon), title: Text(text), trailing: const Icon(Icons.chevron_right), onTap: () => context.push(path));
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          const PageTitle('Cá nhân'),
          if (!api.signedIn) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 12), child: Row(children: [const Expanded(child: Text('Đăng nhập để đồng bộ lịch sử, yêu thích và playlist giữa các thiết bị.')), const SizedBox(width: 12), FilledButton(onPressed: () => context.push('/login'), child: const Text('Đăng nhập'))]))
          else ...[
            if (me != null) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: Avatar(me['name'], size: 48), title: Text(me['name'], style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(me['email'])),
            const SyncStatus(),
            go('/uploads', 'Video đã tải lên', Icons.video_library_outlined), go('/subscriptions', 'Kênh theo dõi', Icons.subscriptions_outlined), go('/notifications', 'Thông báo', Icons.notifications_outlined), go('/devices', 'Thiết bị đang đăng nhập', Icons.devices),
          ],
          const InstallTile(),
          go('/ktv', 'Hát Karaoke', Icons.mic_none), go('/explore', 'Khám phá', Icons.explore_outlined), go('/storage', 'Bộ nhớ và dữ liệu đã lưu', Icons.storage_outlined), go('/settings', 'Cài đặt', Icons.settings_outlined),
          if (api.signedIn) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.logout), title: const Text('Đăng xuất'), onTap: () => signOut(context)),
        ]);
      });
}

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});
  @override
  Widget build(BuildContext context) => NeedLogin(child: Loader<List>(load: () async => (await api.get('/me/sessions'))['items'], builder: (context, items, reload) => ListView(children: [
        const PageTitle('Thiết bị đang đăng nhập'),
        for (final x in items) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.devices), title: Text(x['device'] ?? 'Thiết bị không rõ'), subtitle: Text(x['current'] == true ? 'Thiết bị này' : 'Dùng lần cuối ${fmtAgo(DateTime.tryParse('${x['lastUsedAt'] ?? x['createdAt']}'))}'),
          trailing: x['current'] == true ? null : TextButton(onPressed: () async { if (await confirm(context, 'Đăng xuất thiết bị này?', 'Thiết bị đó phải đăng nhập lại. Có hiệu lực ngay.', 'Đăng xuất') && context.mounted) { await guard(context, () => api.delete('/me/sessions/${x['id']}')); reload(); } }, child: const Text('Đăng xuất'))),
      ])));
}

class StoragePage extends StatefulWidget {
  const StoragePage({super.key});
  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  int? cache;
  Future<void> load() async { final n = await api.cacheBytes(); if (mounted) setState(() => cache = n); }
  @override
  void initState() { super.initState(); load(); }
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([local, queue, searches, sync]), builder: (context, _) {
        final images = PaintingBinding.instance.imageCache;
        Widget row(String title, String sub, String yes, Future<void> Function()? clear) => ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), title: Text(title), subtitle: Text(sub), trailing: TextButton(onPressed: clear, child: Text(yes)));
        return ListView(children: [
          const PageTitle('Bộ nhớ và dữ liệu đã lưu'),
          row('Bản sao thư viện để xem khi mất mạng', cache == null ? 'Đang tính' : fmtBytes(cache!), 'Xóa', () async { await api.clearCache(); await load(); }),
          row('Ảnh thu nhỏ trong bộ nhớ tạm', fmtBytes(images.currentSizeBytes), 'Xóa', () async { images..clear()..clearLiveImages(); setState(() {}); }),
          row('Danh sách file trên máy', '${local.items.length} file, ${fmtBytes(local.bytes)} thông tin. File gốc không tính ở đây.', 'Mở', () async => context.push('/local')),
          row('Hàng đợi phát', '${queue.items.length} mục', 'Xóa', queue.items.isEmpty ? null : () async { if (await confirm(context, 'Xóa hàng đợi?', 'Playlist và lịch sử không bị ảnh hưởng.', 'Xóa')) queue.clear(); }),
          row('Từ khóa đã tìm', '${searches.value.length} từ khóa, chỉ lưu trên máy này', 'Xóa', searches.value.isEmpty ? null : () async => clearSearches()),
          SwitchListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), title: const Text('Ghi nhớ từ khóa đã tìm'), value: saveSearches, onChanged: (v) { setState(() => saveSearches = v); api.store.write('saveSearches', v ? 'on' : 'off').ignore(); }),
          if (sync.waiting > 0) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), title: Text('${sync.waiting} thay đổi chưa đồng bộ'), subtitle: const Text('Không bị xóa bởi các nút ở trên.')),
          const Padding(padding: EdgeInsets.all(24), child: Text('Video đang xem được trình duyệt hoặc trình phát tự lưu tạm và tự dọn. Ứng dụng không tải video YouTube về máy.')),
        ]);
      });
}

class UploadPage extends StatefulWidget {
  const UploadPage({super.key});
  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final title = TextEditingController(), desc = TextEditingController(), tags = TextEditingController(), note = TextEditingController();
  PickedVideo? file;
  String cat = 'other', vis = 'public', rights = 'own';
  bool ok = false;
  double? progress;
  Future<void> send() async {
    if (file == null || title.text.trim().isEmpty) { toast(context, file == null ? 'Hãy chọn file video' : 'Hãy nhập tiêu đề'); return; }
    if (!ok) { toast(context, 'Bạn cần xác nhận có quyền phát hành video này'); return; }
    if (rights != 'own' && note.text.trim().isEmpty) { toast(context, 'Hãy ghi nguồn hoặc giấy phép'); return; }
    setState(() => progress = 0);
    final sent = await guard(context, () => uploadVideo(api, file!, {'title': title.text.trim(), 'description': desc.text, 'category': cat, 'tags': tags.text, 'visibility': vis, 'rightsBasis': rights, 'rightsNote': note.text.trim(), 'rightsConfirmed': 'true'}, (p) { if (mounted) setState(() => progress = p); }));
    if (!mounted) return;
    setState(() => progress = null);
    if (sent) { toast(context, 'Đã tải lên. Video đang được xử lý.'); api.revision.value++; context.go('/uploads'); }
  }
  @override
  Widget build(BuildContext context) {
    final busy = progress != null;
    return NeedLogin(child: ListView(children: [const PageTitle('Tải video lên'), Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: Padding(padding: const EdgeInsets.all(24), child: AbsorbPointer(absorbing: busy, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
      OutlinedButton.icon(onPressed: () async { final f = await pickVideo(); if (f != null && mounted) setState(() { file = f; if (title.text.isEmpty) title.text = f.name.replaceAll(RegExp(r'\.[^.]+$'), ''); }); }, icon: const Icon(Icons.video_file_outlined), label: Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text(file == null ? 'Chọn file video (MP4, MOV, WebM, MKV)' : '${file!.name} · ${(file!.size / 1048576).toStringAsFixed(1)} MB'))),
      TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'Tiêu đề')),
      TextField(controller: desc, minLines: 3, maxLines: 8, maxLength: 5000, decoration: const InputDecoration(labelText: 'Mô tả')),
      TextField(controller: tags, decoration: const InputDecoration(labelText: 'Chủ đề, cách nhau bằng dấu phẩy')),
      Loader<List>(live: false, load: categories, builder: (_, cs, _) => DropdownButtonFormField(isExpanded: true, initialValue: cat, decoration: const InputDecoration(labelText: 'Danh mục'), items: [for (final c in cs) DropdownMenuItem(value: c['slug'] as String, child: Text(c['name']))], onChanged: (v) => cat = v!)),
      DropdownButtonFormField(isExpanded: true, initialValue: vis, decoration: const InputDecoration(labelText: 'Hiển thị'), items: const [DropdownMenuItem(value: 'public', child: Text('Công khai')), DropdownMenuItem(value: 'unlisted', child: Text('Không công khai (ai có liên kết đều xem được)')), DropdownMenuItem(value: 'private', child: Text('Riêng tư'))], onChanged: (v) => vis = v!),
      DropdownButtonFormField(isExpanded: true, initialValue: rights, decoration: const InputDecoration(labelText: 'Quyền đối với video'), items: const [DropdownMenuItem(value: 'own', child: Text('Tôi tự làm và sở hữu')), DropdownMenuItem(value: 'licensed', child: Text('Tôi được cấp phép')), DropdownMenuItem(value: 'cc', child: Text('Giấy phép Creative Commons')), DropdownMenuItem(value: 'public_domain', child: Text('Phạm vi công cộng'))], onChanged: (v) => setState(() => rights = v!)),
      if (rights != 'own') TextField(controller: note, maxLength: 1000, decoration: const InputDecoration(labelText: 'Nguồn hoặc giấy phép')),
      CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: ok, onChanged: (v) => setState(() => ok = v!), title: const Text('Tôi xác nhận có quyền phát hành video này, gồm cả nhạc và hình ảnh bên trong.')),
      if (busy) LinearProgressIndicator(value: progress! >= 1 ? null : progress),
      FilledButton(onPressed: busy ? null : send, child: Text(busy ? (progress! >= 1 ? 'Máy chủ đang kiểm tra...' : 'Đang tải ${(progress! * 100).round()}%') : 'Tải lên')),
    ])))))]));
  }
}
