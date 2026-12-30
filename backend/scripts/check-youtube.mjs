// Kiểm tra khóa YouTube Data API bằng một lượt tìm thật (tốn 1 trong hạn mức ngày). Không in khóa ra màn hình.
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const file = fileURLToPath(new URL('../.env', import.meta.url));
if (existsSync(file)) process.loadEnvFile(file);
const key = process.env.YOUTUBE_API_KEY;
const done = (m, code = 1) => { console.log(m); process.exitCode = code; };
const hints = {
  API_KEY_INVALID: 'Khóa sai. Hãy sao chép lại khóa.', SERVICE_DISABLED: 'Dự án chưa bật YouTube Data API v3.', accessNotConfigured: 'Dự án chưa bật YouTube Data API v3.',
  API_KEY_SERVICE_BLOCKED: 'Khóa đang bị giới hạn cho API khác. Hãy chọn YouTube Data API v3 trong phần API restrictions.',
  API_KEY_HTTP_REFERRER_BLOCKED: 'Khóa đang giới hạn theo trang web. Khóa này dùng ở máy chủ, hãy chọn None hoặc IP addresses.',
  API_KEY_IP_ADDRESS_BLOCKED: 'Khóa không cho phép địa chỉ IP của máy này.', quotaExceeded: 'Đã hết hạn mức tìm trong ngày.', RATE_LIMIT_EXCEEDED: 'Đã hết hạn mức tìm.',
};
if (!key) done('Chưa có khóa. Chạy deploy\\dat-khoa-youtube.ps1 trước.');
else {
  try {
    const r = await fetch(`https://www.googleapis.com/youtube/v3/search?${new URLSearchParams({ part: 'snippet', type: 'video', videoEmbeddable: 'true', maxResults: '3', q: 'diễm xưa karaoke' })}`, { headers: { 'x-goog-api-key': key }, signal: AbortSignal.timeout(10000) });
    const j = await r.json();
    if (r.ok) { done(`Khóa dùng được. Ví dụ kết quả:\n${j.items.map((i) => `- ${i.snippet.title}`).join('\n')}`, 0); }
    else { const why = [...(j.error?.details ?? []), ...(j.error?.errors ?? [])].map((d) => d.reason).filter(Boolean); done(why.map((w) => hints[w]).find(Boolean) ?? `Google từ chối (${r.status} ${why.join(', ')}).`); }
  } catch { done('Không kết nối được tới Google.'); }
}
