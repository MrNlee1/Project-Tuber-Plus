// Dữ liệu mẫu cho môi trường phát triển. Video do FFmpeg tự sinh nên không vướng bản quyền.
// Dùng: node scripts/seed.mjs [http://localhost:8080]
import { execFile } from 'node:child_process';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
const base = process.argv[2] ?? 'http://localhost:8080', run = promisify(execFile);
if (!/^http:\/\/(localhost|127\.0\.0\.1)(:|$)/.test(base)) throw new Error('Chỉ nạp dữ liệu mẫu vào máy cục bộ');
const dir = await mkdtemp(join(tmpdir(), 'tuber-seed-'));
const call = async (m, p, body, token) => {
  const r = await fetch(base + p, { method: m, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(body instanceof FormData || !body ? {} : { 'content-type': 'application/json' }) }, body: body instanceof FormData ? body : body ? JSON.stringify(body) : undefined });
  if (!r.ok) throw new Error(`${m} ${p} ${r.status} ${await r.text()}`);
  return r.status === 204 ? null : r.json();
};
const V = [
  ['Thử nghiệm', 'Mandelbrot: bay vào vô tận', 'education', 'toán học,fractal', 'mandelbrot=size=1280x720:rate=30', 40],
  ['Thử nghiệm', 'Trò chơi sự sống của Conway', 'tech', 'toán học,mô phỏng', 'life=size=320x180:rate=30:mold=10:ratio=0.12:death_color=#0E3B43:life_color=#19C6B0,scale=1280:720:flags=neighbor', 30],
  ['Thử nghiệm', 'Automaton tế bào quy tắc 110', 'tech', 'mô phỏng', 'cellauto=size=320x180:rule=110:rate=30,scale=1280:720:flags=neighbor', 20],
  ['Phòng Màu', 'Dải màu chuyển động chậm', 'film', 'màu sắc,thư giãn', 'gradients=size=1280x720:rate=30:speed=0.02:c0=#19C6B0:c1=#0E1012:c2=#FFB648', 30],
  ['Phòng Màu', 'Bảng màu chuẩn SMPTE và âm 440 Hz', 'tech', 'kỹ thuật,màu sắc', 'smptehdbars=size=1920x1080:rate=30', 15],
  ['Phòng Màu', 'Sierpinski: thảm hoa văn', 'education', 'toán học,fractal', 'sierpinski=size=1280x720:rate=30:type=carpet', 20],
  ['Phòng Màu', 'Màu dọc', 'film', 'màu sắc', 'gradients=size=720x1280:rate=30:speed=0.05:c0=#FFB648:c1=#19C6B0', 10],
  ['Thử nghiệm', 'Fractal dọc', 'education', 'fractal', 'mandelbrot=size=720x1280:rate=30', 12],
];
try {
  const users = {};
  for (const name of new Set(V.map((v) => v[0]))) users[name] = (await call('POST', '/auth/register', { name, email: `${randomBytes(5).toString('hex')}@example.test`, password: randomBytes(16).toString('hex') })).accessToken;
  await Promise.all(V.map(async ([ch, title, category, tags, src, dur], i) => {
    const f = join(dir, `${i}.mp4`);
    await run('ffmpeg', ['-y', '-v', 'error', '-f', 'lavfi', '-i', src, '-f', 'lavfi', '-i', `sine=frequency=${220 + i * 55}`, '-t', String(dur), '-af', 'volume=0.1', '-c:v', 'libx264', '-preset', 'ultrafast', '-threads', '3', '-pix_fmt', 'yuv420p', '-c:a', 'aac', f]);
    const form = new FormData();
    for (const [k, v] of Object.entries({ title, category, tags, description: 'Video mẫu sinh bằng FFmpeg để thử ứng dụng.', rightsBasis: 'own', rightsConfirmed: 'true' })) form.set(k, v);
    form.set('file', new Blob([await readFile(f)]), 'x.mp4');
    const { id } = await call('POST', '/videos', form, users[ch]);
    if (i === 0) globalThis.first = { id, token: users[ch] };
    console.log('đã tải', title);
  }));
  for (let i = 0; i < 400; i++) { if ((await call('GET', `/videos/${first.id}`, null, first.token)).status === 'ready') break; await new Promise((r) => setTimeout(r, 250)); }
  await call('PUT', `/videos/${first.id}/subtitles/vi`, { label: 'Tiếng Việt', text: '1\n00:00:01,000 --> 00:00:10,000\nTập Mandelbrot\n\n2\n00:00:10,500 --> 00:00:30,000\nCàng phóng to càng thấy chi tiết mới' }, first.token);
} finally { await rm(dir, { recursive: true, force: true }); }
