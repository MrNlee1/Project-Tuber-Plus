// Chuyển mục không ngắt video: mọi mục trong thanh bên đều giữ video ở khung nhỏ. Cửa sổ nổi, bố cục hai cột. Không tốn lượt tìm.
import { writeFileSync } from 'node:fs';
import { browser, btn, call, check, ok, open, results, says, shot, tap, until, video, ytState } from './lib.mjs';
const emb = (p) => p.frames().filter((x) => /youtube(-nocookie)?\.com\/embed\//.test(x.url()) && !x.parentFrame()?.url().includes('float.html'));
const yt = (await call('GET', '/youtube/popular?category=music')).items.filter((v) => v.durationS > 120), own = (await call('GET', '/feed?limit=20&kind=video')).items.sort((a, b) => b.durationS - a.durationS)[0];
const menu = ['Trang chủ', 'Hát Karaoke', 'Video ngắn', 'Khám phá', 'Kênh theo dõi', 'Nhạc', 'File trên máy', 'Hàng đợi', 'Lịch sử', 'Playlist', 'Video yêu thích', 'Thư viện cá nhân', 'Cài đặt'];
const wide = { viewport: { width: 1915, height: 949 } };
const state = async (p) => (emb(p).length ? ytState(emb(p)[0]) : video(p));
const start = (p) => until(async () => { const s = await state(p); return s?.t > 0.6 && !s.paused && !s.ad && s; }, 'video phát', 30000);
const tour = async (p, first) => { let t = first.t; const same = emb(p)[0]; if (same) await same.evaluate(() => { window.dau = 1; });
  for (const m of menu) { await tap(p, p.getByRole('button', { name: m, exact: true }).first()); await p.waitForTimeout(700); const s = await until(async () => { const x = await state(p); return x && !x.paused && x.t > t && x; }, `còn phát ở mục ${m}`, 6000); ok(await p.getByRole('button', { name: 'Đóng trình phát' }).count() === 1, `mất khung nhỏ ở mục ${m}`); t = s.t; if (m === 'Hát Karaoke' && same) await shot(p, '31-karaoke-khung-nho'); }
  if (same) ok(emb(p).length === 1 && await emb(p)[0].evaluate(() => window.dau) === 1, 'khung YouTube bị tải lại'); return `${menu.length} mục, ${first.t.toFixed(1)} → ${t.toFixed(1)} s`; };
async function youtube() {
  const p = await open('yt', wide, `#/youtube/${yt[0].id}`);
  await check('MỤC', 'Trang phát hai cột: khung hình, danh sách kết hợp, video liên quan', async () => { await start(p); await says(p, /Danh sách kết hợp/); await says(p, /Liên quan trên YouTube/); await p.waitForTimeout(1200); await shot(p, '30-phat-nhac-hai-cot'); const b = await emb(p)[0].frameElement().then((e) => e.boundingBox()); ok(b.width > 1150 && b.x + b.width < 1500, JSON.stringify(b)); return `khung ${b.width | 0}x${b.height | 0}`; }, p);
  await check('MỤC', 'YouTube: đi hết các mục, không ngắt, không tải lại', async () => tour(p, await start(p)), p);
  await check('MỤC', 'Vào Video ngắn lúc đang xem: chờ bấm, bấm thì mới đổi', async () => { await tap(p, p.getByRole('button', { name: 'Video ngắn', exact: true }).first()); await p.waitForTimeout(1500); await tap(p, 'Phát video ngắn này'); await until(async () => await p.getByRole('button', { name: 'Đóng trình phát' }).count() === 0 && (await video(p) ?? await state(p))?.t > 0.3, 'video ngắn phát', 20000); }, p);
}
async function library() {
  const p = await open('kho', wide, `#/watch/${own.id}`);
  await check('MỤC', 'Video trong kho: đi hết các mục, không ngắt', async () => tour(p, await start(p)), p);
  await check('MỤC', 'Video trong kho: sang tab trình duyệt khác vẫn phát', async () => { const a = await video(p); await p.evaluate(() => { Object.defineProperty(document, 'visibilityState', { value: 'hidden', configurable: true }); document.dispatchEvent(new Event('visibilitychange')); window.dispatchEvent(new Event('blur')); }); await p.waitForTimeout(2500); const b = await video(p); ok(!b.paused && b.t > a.t + 1.5, JSON.stringify([a.t, b.t, b.paused])); return `${a.t.toFixed(1)} → ${b.t.toFixed(1)} s`; }, p);
}
async function floating() {
  const p = await open('noi', wide, `#/youtube/${yt[1].id}`), inside = () => p.evaluate(() => { const f = tuberFloat.frame; return !!f; });
  await check('NỔI', 'YouTube: mở cửa sổ nổi, trình phát trong trang dừng, chỉ một nơi phát', async () => { const a = await start(p); await tap(p, 'Cửa sổ nổi'); await until(inside, 'cửa sổ nổi'); await until(async () => { const q = await p.evaluate(() => { const f = tuberFloat.frame?.contentDocument?.getElementById('p'); return f?.tagName === 'IFRAME'; }); return q; }, 'trình phát trong cửa sổ', 15000); await says(p, /Đang phát ở cửa sổ nổi/); await until(async () => (await ytState(emb(p)[0]))?.paused, 'khung trong trang dừng'); await until(() => p.evaluate(() => { const w = tuberFloat.frame.contentWindow; const y = w.YT?.get?.('p'); return y?.getPlayerState?.() === 1 && y.getCurrentTime() > 1; }), 'cửa sổ nổi phát', 20000); return `từ ${a.t.toFixed(1)} s`; }, p);
  await check('NỔI', 'Đóng cửa sổ: trang phát tiếp đúng chỗ', async () => { await p.waitForTimeout(9000); const t = await p.evaluate(() => tuberFloat.frame.contentWindow.YT.get('p').getCurrentTime()); await tap(p, 'Đưa video về trang'); const s = await until(async () => { const x = await ytState(emb(p)[0]); return x && !x.paused && x.t >= t - 1 && x.t < t + 6 && x; }, 'phát tiếp đúng chỗ trong trang', 6000); ok(!(await inside()), 'cửa sổ còn mở'); return `${t.toFixed(1)} → ${s.t.toFixed(1)} s`; }, p);
}
async function seek() {
  const p = await open('tua', {}, `#/youtube/${yt[3].id}`);
  await check('MỤC', 'YouTube: kéo thanh thời gian ở trang Đang phát thì tua thật, kể cả đoạn chưa tải', async () => { const a = await start(p); await p.evaluate(() => { location.hash = '#/now'; }); const s = p.getByRole('slider').first(); await s.waitFor({ state: 'attached' }); await p.waitForTimeout(1200); const b = await s.boundingBox(), e = await p.getByRole('slider').last().boundingBox(), x0 = b.x + 20, x1 = e.x + 24; await p.mouse.click(x0 + (x1 - x0) * .7, b.y + b.height / 2); const z = await until(async () => { const x = await state(p); return x && !x.paused && x.t > x.d * .6 && x.t < x.d * .8 && x; }, 'tua tới 70%', 12000); return `${a.t.toFixed(0)} → ${z.t.toFixed(0)}/${z.d.toFixed(0)} s`; }, p);
}
async function phone() {
  const p = await open('dien-thoai', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }, `#/youtube/${yt[2].id}`);
  await check('MỤC', 'Điện thoại: khung hình ghim trên, danh sách ở dưới', async () => { await start(p); await p.waitForTimeout(1000); await shot(p, '32-mobile-phat-nhac'); const b = await (await emb(p)[0].frameElement()).boundingBox(); ok(b.width > 380 && b.y < 80, JSON.stringify(b)); }, p);
}
await Promise.all([youtube(), library(), floating(), phone(), seek()]);
const v = browser.version(); await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL('../evidence/web-tabs.txt', import.meta.url), `Edge ${v}\n` + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
