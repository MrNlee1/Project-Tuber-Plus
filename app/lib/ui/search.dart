import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_state.dart';
import 'free_music.dart';
import '../models.dart';
import 'voice_button.dart';
import 'widgets.dart';

/// Từ khóa đã tìm, chỉ lưu trên thiết bị này.
final searches = ValueNotifier<List<String>>(const []);
bool saveSearches = true;
Future<void> loadSearches() async {
  try { searches.value = [...jsonDecode(await api.store.read('searches') ?? '[]')]; } catch (_) {}
  saveSearches = await api.store.read('saveSearches') != 'off';
}
void rememberSearch(String q) { if (saveSearches && q.isNotEmpty) _setSearches([q, ...searches.value.where((x) => x != q)].take(20).toList()); }
void _setSearches(List<String> v) { searches.value = v; api.store.write('searches', jsonEncode(v)).ignore(); }
void clearSearches() => _setSearches(const []);

/// Ba ngữ cảnh tìm tách riêng: video thường, video ngắn, nhạc.
class SearchPage extends StatefulWidget {
  const SearchPage(this.q, {super.key, this.kind = 'video'});
  final String q, kind;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final text = TextEditingController(text: widget.q);
  String sort = 'relevance';
  String? duration;
  bool get shorts => widget.kind == 'short';
  bool get music => widget.kind == 'music';
  String _path(String q, String kind) => kind == 'short' ? '/shorts/search?q=${Uri.encodeQueryComponent(q)}' : '/search?q=${Uri.encodeQueryComponent(q)}${kind == 'music' ? '&k=music' : ''}';
  void go(String v) { if (v.trim().isNotEmpty) context.replace(_path(v.trim(), widget.kind)); }
  @override
  void initState() { super.initState(); if (widget.q.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => rememberSearch(widget.q)); }
  /// Trong video ngắn: mở và lướt trong đúng kết quả tìm.
  void openShort(Video v, List<Video> all) => context.push('/shorts?v=${v.id}', extra: [...all]);

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 700, q = widget.q, what = shorts ? 'video ngắn' : music ? 'bài hát' : 'video';
    return Column(children: [
      if (phone || shorts || music) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: TextField(controller: text, autofocus: q.isEmpty, textInputAction: TextInputAction.search, decoration: InputDecoration(hintText: shorts ? 'Tìm video ngắn' : music ? 'Tìm nhạc' : 'Tìm kiếm', prefixIcon: const Icon(Icons.search), suffixIcon: VoiceButton((t) { text.text = t; go(t); })), onSubmitted: go)),
      SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), children: [
        for (final (k, l) in const [('video', 'Video'), ('short', 'Video ngắn'), ('music', 'Nhạc')]) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(l), selected: widget.kind == k, onSelected: (_) => context.replace(_path(text.text.trim(), k)))),
        if (q.isNotEmpty) ...[
          const VerticalDivider(),
          for (final (k, l) in const [('relevance', 'Liên quan'), ('newest', 'Mới nhất'), ('views', 'Xem nhiều')]) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(l), selected: sort == k, onSelected: (_) => setState(() => sort = k))),
          if (!shorts) ...[const VerticalDivider(), for (final (k, l) in const [('short', 'Dưới 4 phút'), ('medium', '4–20 phút'), ('long', 'Trên 20 phút')]) Padding(padding: const EdgeInsets.only(right: 8), child: FilterChip(label: Text(l), selected: duration == k, onSelected: (on) => setState(() => duration = on ? k : null)))],
        ],
      ])),
      if (q.isEmpty) Expanded(child: ValueListenableBuilder(valueListenable: searches, builder: (_, h, _) => h.isEmpty ? Message(Icons.search, 'Nhập từ khóa để tìm $what. Gõ không dấu vẫn tìm được.') : ListView(children: [
        Padding(padding: const EdgeInsets.fromLTRB(24, 8, 12, 0), child: Row(children: [const Expanded(child: Text('Tìm gần đây', style: TextStyle(fontWeight: FontWeight.w700))), TextButton(onPressed: clearSearches, child: const Text('Xóa hết'))])),
        for (final x in h) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.history), title: Text(x), onTap: () => go(x), trailing: IconButton(tooltip: 'Xóa', icon: const Icon(Icons.close), onPressed: () => _setSearches([...h]..remove(x)))),
      ]))) else
        Expanded(child: PagedVideos(key: ValueKey('$q|$sort|$duration'), onTap: shorts ? openShort : null,
            fetch: (l, o) => api.videos('/search', {'q': q, 'sort': sort, 'duration': duration, 'limit': l, 'offset': o, 'kind': shorts ? 'short' : 'video', if (music) 'category': 'music'}),
            header: shorts ? null : music ? FreeMusicStrip(q: q) : Loader<List>(key: ValueKey(q), live: false, load: () async => (await api.get('/search', {'q': q, 'limit': 1}))['channels'], builder: (_, cs, _) => Column(children: [for (final c in cs) ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: Avatar(c['name'], size: 44), title: Text(c['name']), subtitle: Text('${fmtCount(c['subscriberCount'])} người theo dõi'), onTap: () => context.push('/channel/${c['id']}'))])),
            // Mỗi trang tìm YouTube tốn một lượt trong hạn mức ngày nên không tự tải thêm.
            youtube: YouTubeSection(key: ValueKey('yt$q|$sort|$duration'), path: '/youtube/search', onTap: shorts ? openShort : null, query: {'q': q, 'sort': sort, 'duration': shorts ? null : duration, if (shorts || music) 'kind': widget.kind}),
            empty: Message(Icons.search_off, 'Không tìm thấy $what nào cho "$q" trong kho TuBer Plus.'))),
    ]);
  }
}
