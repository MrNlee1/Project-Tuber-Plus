import 'package:flutter/material.dart';

import '../app_state.dart';
import '../voice.dart';

String voiceError(String code) => switch (code) {
      'not-allowed' || 'service-not-allowed' => 'Chưa dùng được micro ở đây. Hãy cho phép micro cho trang này, hoặc bấm nút micro trên bàn phím để nói.',
      'network' => 'Không nhận được giọng nói vì mất mạng.',
      'audio-capture' => 'Không tìm thấy micro.',
      'unsupported' => 'Máy này chưa có bộ nhận giọng nói. Hãy bấm nút micro trên bàn phím để nói.',
      _ => 'Chưa nghe rõ. Hãy thử lại.',
    };

/// Nghe một câu rồi trả về chữ; null khi người dùng hủy hoặc không nghe được. Video đang phát tạm dừng trong lúc nghe.
Future<String?> askVoice(BuildContext context) async {
  final id = player.session, was = player.state.playing;
  if (was) player.toggle();
  (String, String)? r;
  if (Voice.ownScreen) { r = await Voice.listen((_) {}); } else { r = await showDialog<(String, String)>(context: context, builder: (_) => const _Listening()); }
  if (was && player.session == id && !player.state.playing) player.toggle();
  if (r == null) return null;
  final text = r.$1.trim().replaceAll(RegExp(r'[.?!]+$'), '');
  if (text.isNotEmpty) return text;
  if (r.$2 != 'cancel' && r.$2 != 'aborted') notice(voiceError(r.$2));
  return null;
}

class _Listening extends StatefulWidget {
  const _Listening();
  @override
  State<_Listening> createState() => _ListeningState();
}

class _ListeningState extends State<_Listening> {
  String text = '';
  bool _closed = false;
  @override
  void initState() {
    super.initState();
    Voice.listen((t) { if (mounted) setState(() => text = t); }).then((r) { if (mounted && !_closed) { _closed = true; Navigator.pop(context, r); } });
  }
  @override
  void dispose() { if (!_closed) Voice.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Đang nghe…'),
      content: SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [
        CircleAvatar(radius: 36, backgroundColor: s.primary, child: Icon(Icons.mic, size: 36, color: s.onPrimary)),
        Text(text.isEmpty ? 'Hãy nói tên bài hát hoặc video' : text, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: text.isEmpty ? s.onSurfaceVariant : null)),
        Text('Trình duyệt chuyển tiếng nói thành chữ bằng dịch vụ của Google hoặc Apple. TuBer Plus không lưu âm thanh.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: s.onSurfaceVariant)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')), FilledButton(onPressed: Voice.stop, child: const Text('Xong'))],
    );
  }
}

/// Nút micro cạnh ô tìm. Ẩn khi thiết bị không nhận được giọng nói.
class VoiceButton extends StatelessWidget {
  const VoiceButton(this.onText, {super.key});
  final void Function(String) onText;
  @override
  Widget build(BuildContext context) => !Voice.ok ? const SizedBox.shrink() : IconButton(tooltip: 'Tìm bằng giọng nói', icon: const Icon(Icons.mic), onPressed: () async { final t = await askVoice(context); if (t != null && context.mounted) onText(t); });
}
