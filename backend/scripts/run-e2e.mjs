// Dựng stack riêng, sinh video mẫu bằng FFmpeg, chạy các file test song song rồi dọn sạch.
import { spawn, execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { freePort, startStack, waitHealthy } from './stack.mjs';

const dir = mkdtempSync(join(tmpdir(), 'tuber-e2e-'));
const fx = join(dir, 'fx'); mkdirSync(fx);
const ff = (...a) => execFileSync('ffmpeg', ['-y', '-v', 'error', ...a]);
const tone = ['-f', 'lavfi', '-i', 'sine=frequency=440'];
ff('-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=30', ...tone, '-t', '6', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', join(fx, 'land.mp4'));
ff('-f', 'lavfi', '-i', 'testsrc2=size=360x640:rate=30', ...tone, '-t', '4', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', join(fx, 'tall.mp4'));
ff('-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=30', '-t', '4', '-c:v', 'libvpx', '-deadline', 'realtime', join(fx, 'silent.webm'));
writeFileSync(join(fx, 'fake.mp4'), 'day khong phai video');
writeFileSync(join(fx, 'evil.mp4'), `#EXTM3U\n#EXT-X-TARGETDURATION:6\n#EXTINF:6,\nfile:///${join(fx, 'land.mp4').replaceAll('\\', '/')}\n#EXT-X-ENDLIST\n`);

// YouTube Data API giả: chỉ để kiểm tra cách backend gọi và ánh xạ dữ liệu.
const yt = createServer((q, r) => {
  const u = new URL(q.url, 'http://x'); r.setHeader('content-type', 'application/json');
  if (q.headers['x-goog-api-key'] !== 'test-key' || u.searchParams.has('key')) { r.statusCode = 400; return r.end('{}'); }
  if (u.searchParams.get('q') === 'hetquota') { r.statusCode = 403; return r.end('{}'); }
  if (u.pathname.endsWith('/playlistItems') && u.searchParams.get('playlistId').startsWith('UUSH')) { // playlist Shorts của kênh
    if (u.searchParams.get('playlistId') === 'UUSHloi') { r.statusCode = 500; return r.end('{}'); }
    const id = u.searchParams.get('videoId'); return r.end(JSON.stringify({ items: id === 'videodoc001' ? [{ contentDetails: { videoId: id } }] : [] }));
  }
  if (u.pathname.endsWith('/playlistItems')) return r.end(JSON.stringify({ items: ['cungkenh001', 'cungkenh002', 'camnhung001'].map((videoId) => ({ contentDetails: { videoId } })) }));
  if (u.searchParams.get('part').includes('player') && u.searchParams.has('id')) return r.end(JSON.stringify({ items: u.searchParams.get('id').split(',').map((id) => ({ id, snippet: { title: `Phim hay ${id}`, channelId: 'UC1', channelTitle: 'Kênh YT', categoryId: '1' }, contentDetails: { duration: id === 'cungkenh002' ? 'PT30S' : 'PT9M' }, status: { embeddable: id !== 'camnhung001' }, player: id === 'cungkenh002' ? { embedWidth: '405', embedHeight: '720' } : { embedWidth: '1280', embedHeight: '720' } })) }));
  r.end(JSON.stringify(u.pathname.endsWith('/search') ? { items: [{ id: { videoId: 'abc12345678' } }], nextPageToken: 'N2' }
    : { nextPageToken: 'P2', items: [{ id: 'khongnhung1', snippet: { title: 'Cấm nhúng' }, contentDetails: { duration: 'PT1M' }, status: { embeddable: false } }, { id: 'abc12345678', snippet: { title: 'Mẫu', channelId: 'UC1', channelTitle: 'Kênh YT', publishedAt: '2026-01-01T00:00:00Z', thumbnails: { medium: { url: 'https://i.ytimg.com/vi/abc12345678/mqdefault.jpg' } } }, contentDetails: { duration: 'PT1H2M3S' }, statistics: { viewCount: '42' }, status: { embeddable: true } }, ...(u.searchParams.get('part').includes('player') ? [{ id: 'videodoc001', snippet: { title: 'Dọc', channelId: 'UC1', channelTitle: 'Kênh YT' }, contentDetails: { duration: 'PT30S' }, status: { embeddable: true }, player: { embedWidth: '405', embedHeight: '720' } }, ...[['docthuong01', 'UC1'], ['khongro0001', 'UCloi']].map(([id, channelId]) => ({ id, snippet: { title: 'Dọc nhưng không phải Shorts', channelId, channelTitle: 'Kênh YT' }, contentDetails: { duration: 'PT30S' }, status: { embeddable: true }, player: { embedWidth: '405', embedHeight: '720' } }))] : [])] }));
});
// Internet Archive giả.
const ia = createServer((q, r) => {
  const u = new URL(q.url, 'http://x'); r.setHeader('content-type', 'application/json');
  const cc = 'http://creativecommons.org/licenses/by-nc/4.0/', k = u.searchParams.get('q') ?? '';
  if (k.includes('sap')) { r.statusCode = 503; return r.end('{}'); }
  if (u.pathname === '/advancedsearch.php') return r.end(JSON.stringify({ response: { numFound: 30, docs: [{ identifier: 'alb1', title: `Album ${/title:\(([^)]*)/.exec(k)?.[1] ?? 'hay'}`, creator: ['Nghệ sĩ A', 'B'], licenseurl: cc }, { identifier: 'khongphep', title: 'X', licenseurl: 'http://example.com/' }] } }));
  if (u.pathname.startsWith('/services/img/')) { r.setHeader('content-type', u.pathname.endsWith('alb1') ? 'image/jpeg' : 'text/html'); return r.end('anh'); }
  const id = u.pathname.split('/').pop(), f = (name, x = {}) => ({ name, format: 'VBR MP3', source: 'original', ...x });
  r.end(JSON.stringify(id === 'la' ? {} : { metadata: { identifier: id, title: 'Album', creator: 'Nghệ sĩ A', licenseurl: cc, collection: id === 'ngoai' ? ['opensource_audio'] : ['netlabels', 'x'] },
    files: [f('b 2.mp3', { title: 'Hai', track: '2', length: '02:05' }), f('a.mp3', { title: 'Một', track: '1/2', length: '61.4', artist: 'C' }), f('a_64kb.mp3', { format: '64Kbps MP3', source: 'derivative', original: 'a.mp3' }), f('bia.jpg', { format: 'JPEG' })] }));
});
const iaPort = await freePort(); ia.listen(iaPort, '127.0.0.1');
const ytPort = await freePort(); yt.listen(ytPort, '127.0.0.1');

const stack = await startStack({ dir, persistent: true });
const port = await freePort(); const base = `http://127.0.0.1:${port}`;
const secrets = { JWT_SECRET: 'e2e-jwt-secret-0123456789-0123456789', MEDIA_SECRET: 'e2e-media-secret-0123456789-0123456789' };
const api = spawn(process.execPath, ['--enable-source-maps', 'dist/src/main.js'], { stdio: 'inherit', env: { ...process.env, ...stack.env, ...secrets, PORT: String(port), PUBLIC_BASE_URL: base, DATA_DIR: join(dir, 'data'), ARCHIVE_BASE: `http://127.0.0.1:${iaPort}`, RATE_LIMIT_SCALE: '20', TRANSCODE_CONCURRENCY: '4', YOUTUBE_API_KEY: 'test-key', YOUTUBE_API_BASE: `http://127.0.0.1:${ytPort}` } });
let code = 1;
try {
  await waitHealthy(base);
  code = await new Promise((ok) => spawn(process.execPath, ['--test', '--test-concurrency=6', ...(process.env.CI_REPORTER ? ['--test-reporter', process.env.CI_REPORTER] : []), 'dist/test/e2e/*.test.js'], { stdio: 'inherit', env: { ...process.env, BASE: base, FX: fx, DATABASE_URL: stack.env.DATABASE_URL } }).on('exit', ok));
} catch (e) { console.error(e); } finally {
  api.kill(); yt.close(); ia.close(); await stack.stop();
  for (let i = 0; i < 10; i++) { try { rmSync(dir, { recursive: true, force: true }); break; } catch { await new Promise((r) => setTimeout(r, 300)); } }
}
process.exit(code ?? 1);
