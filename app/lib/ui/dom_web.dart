import 'package:web/web.dart' as web;

/// Khi có hộp thoại hoặc menu đè lên khung YouTube, iframe phải thôi nhận chuột; nếu không, cú bấm sẽ rơi vào iframe.
void shieldFrames(bool on) => web.document.body?.classList.toggle('shield', on);
