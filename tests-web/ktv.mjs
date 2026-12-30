// Kiểm thử phòng hát Karaoke trên Edge. Bước YouTube cần Internet và mở một video công khai bằng trình phát chính thức.
import { writeFileSync } from 'node:fs';
import { browser, call, check, errors, fill, hosts, ok, open, results, shot, tap, until, video, WEB } from './lib.mjs';
const items = (await call('GET', '/feed?limit=24')).items, a = items.find((v) => v.title.startsWith('Mandelbrot')), b = items.find((v) => v.title.startsWith('Trò chơi'));
const yt = (await call('GET', '/youtube/status')).enabled;
const p = await open('ktv'), step = (n, f) => check('KTV', n, f, p);
const field = /Tìm bài hát/, search = async (q) => { await fill(p, field, q); await p.keyboard.press('Enter'); };
const srcTitle = () => p.evaluate(() => navigator.mediaSession.metadata?.title);
await step('Tìm không dấu trong kho và hát ngay', async () => {
  await p.goto(`${WEB}/#/ktv`); await search('mandelbrot'); await tap(p, p.getByRole('button', { name: /Mandelbrot/ }).first());
  await until(async () => { const v = await video(p); return v && !v.paused && v.t > 0.5; }, 'bài đầu phát'); ok(await srcTitle() === a.title, await srcTitle());
});
await step('Lời bài hát tự bật', () => until(async () => (await video(p)).tracks.some((t) => t.mode === 'showing'), 'phụ đề hiện'));
await step('Thêm bài thứ hai vào hàng chờ', async () => {
  await tap(p, p.getByLabel(field).first()); await p.waitForTimeout(200); await p.keyboard.press('Control+A'); await p.keyboard.type('tro choi'); await p.keyboard.press('Enter');
  await tap(p, p.getByRole('button', { name: /Trò chơi sự sống/ }).first()); await p.getByText(/Tiếp theo: Trò chơi/).first().waitFor({ state: 'attached' }); await shot(p, '10-ktv');
});
await step('Mở rộng sân khấu, bài không bị phát lại từ đầu', async () => {
  const t = (await video(p)).t; await tap(p, 'Mở rộng sân khấu'); await until(() => p.evaluate(() => document.querySelector('video').getBoundingClientRect().width > innerWidth - 4), 'sân khấu rộng hết màn hình');
  await p.waitForTimeout(600); const v = await video(p); ok(v.t >= t && !v.paused && v.n === 1, JSON.stringify(v)); await shot(p, '11-ktv-san-khau');
});
await step('Hết bài tự chuyển sang bài sau', async () => {
  await p.evaluate(() => { const v = document.querySelector('video'); v.currentTime = v.duration - 1; });
  await until(async () => (await srcTitle()) === b.title && !(await video(p)).paused && (await video(p)).t > 0.5, 'bài hai phát'); await tap(p, 'Thu nhỏ sân khấu');
});
const own = [...hosts]; // khi bật tìm YouTube: ảnh từ i.ytimg.com, phông cho emoji trong tiêu đề từ fonts.gstatic.com
await check('KTV', 'Hát từ kho: không kết nối máy chủ lạ', async () => { ok(own.every((h) => h.startsWith('localhost:') || (yt && ['i.ytimg.com', 'fonts.gstatic.com'].includes(h))), own.join()); return own.join(', '); });
if (!yt) await step('Chưa có khóa API: hiện hướng dẫn', () => p.getByRole('button', { name: 'Tìm trên YouTube' }).waitFor({ state: 'attached' }));
else await step('Tìm bài thật trên YouTube rồi hát', async () => {
  const res = p.waitForResponse((x) => x.url().includes('/youtube/search') && x.request().method() === 'GET' && /xua|x%C6%B0a/i.test(x.url()));
  await tap(p, p.getByLabel(field).first()); await p.waitForTimeout(200); await p.keyboard.press('Control+A'); await p.keyboard.type('diem xua'); await p.keyboard.press('Enter');
  const list = (await (await res).json()).items; ok(list.length > 0, 'không có kết quả');
  const at = p.getByRole('button', { name: list[0].title.slice(0, 20) }).first(); await at.waitFor({ state: 'attached' }); await p.waitForTimeout(1500); await shot(p, '14-ktv-tim-youtube');
  await tap(p, at); await p.getByText(/Tiếp theo: /).first().waitFor({ state: 'attached' }); await tap(p, 'Bài tiếp theo');
  const f = await until(() => p.frames().find((x) => /youtube(-nocookie)?\.com\/embed\//.test(x.url())), 'khung nhúng', 20000);
  await until(() => f.evaluate(() => document.querySelector('video')?.currentTime > 1).catch(() => false), 'YouTube phát', 30000).finally(() => shot(p, '15-ktv-hat-youtube'));
  return `${list.length} kết quả; đang hát: ${list[0].title}`;
});
await step('Dán liên kết YouTube, phát bằng trình phát chính thức', async () => {
  await tap(p, p.getByLabel(field).first()); await p.waitForTimeout(200); await p.keyboard.press('Control+A'); await p.keyboard.type('https://youtu.be/jNQXAC9IVRw'); await p.keyboard.press('Enter');
  await p.getByText(/Tiếp theo: Video YouTube/).first().waitFor({ state: 'attached' }); await tap(p, 'Bài tiếp theo');
  const f = await until(() => p.frames().find((x) => /^https:\/\/www\.youtube(-nocookie)?\.com\/embed\//.test(x.url())), 'khung nhúng YouTube', 20000);
  const s = await until(() => f.evaluate(() => { const v = document.querySelector('video'); return v && v.currentTime > 0.5 && { t: v.currentTime, w: v.videoWidth }; }).catch(() => null), 'YouTube phát', 20000).catch(async (e) => { throw new Error(`${e.message}: ${(await f.evaluate(() => document.body.innerText).catch(() => '')).slice(0, 160)}`); });
  await shot(p, '12-ktv-youtube'); await p.getByText(/Me at the zoo/).first().waitFor({ state: 'attached' }); return `${new URL(f.url()).host}, ${s.t.toFixed(1)} s`;
});
await step('Rời trang: bài đang hát thu nhỏ, cùng một khung; đóng thì dừng hẳn', async () => { const e = () => p.frames().filter((x) => /youtube(-nocookie)?\.com\/embed\//.test(x.url())); const [f] = e(); await f.evaluate(() => { window.dau = 1; }); await tap(p, 'Cài đặt'); await p.waitForTimeout(900); ok(e().length === 1 && await e()[0].evaluate(() => window.dau) === 1, 'khung bị tải lại'); await tap(p, 'Đóng trình phát'); await until(() => e().length === 0, 'khung YouTube bị gỡ'); });
await browser.close();
const n = results.filter((r) => r.ok).length, own_err = errors.filter((e) => !/youtube|google|ERR_|Permissions|third-party/i.test(e));
if (own_err.length) console.log('Console:', own_err.slice(0, 5).join('\n'));
writeFileSync(new URL('../evidence/web-ktv.txt', import.meta.url), results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
