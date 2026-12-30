// Kiểm thử video YouTube hiện sẵn trên trang chủ và trang tìm kiếm. Cần khóa API và Internet; tốn tối đa 1 lượt tìm.
import { writeFileSync } from 'node:fs';
import { browser, call, check, hosts, ok, open, results, shot, tap, until, WEB } from './lib.mjs';
ok((await call('GET', '/youtube/status')).enabled, 'Máy chủ chưa có khóa YouTube');
const list = (await call('GET', '/youtube/popular')).items;
const card = (p, v) => p.getByRole('button', { name: v.title.slice(0, 18) }).first();
const wheel = async (p, loc) => { for (let i = 0; i < 25; i++) { const b = await loc.boundingBox().catch(() => null); if (b && b.y > 80 && b.y + b.height / 2 < p.viewportSize().height - 80) return; await p.mouse.move(700, 450); await p.mouse.wheel(0, 260); await p.waitForTimeout(200); } throw new Error('cuộn không thấy video YouTube'); };
const plays = async (p) => { const f = await until(() => p.frames().find((x) => /youtube(-nocookie)?\.com\/embed\//.test(x.url())), 'khung nhúng', 20000); await until(() => f.evaluate(() => document.querySelector('video')?.currentTime > 1).catch(() => false), 'YouTube phát', 25000); ok(p.context().pages().length === 1, 'không được mở tab mới'); return new URL(f.url()).host; };
async function home() {
  const p = await open('home');
  await check('YT', 'Trang chủ hiện sẵn video YouTube', async () => { ok(list.length > 10, `chỉ có ${list.length}`); await p.waitForTimeout(1500); await shot(p, '16-trang-chu-dau'); await wheel(p, card(p, list[0])); await p.waitForTimeout(1500); await shot(p, '17-trang-chu-youtube'); return `${list.length} video ở trang đầu`; }, p);
  await check('YT', 'Bấm video là phát ngay trong trang', async () => { await tap(p, card(p, list[0])); const h = await plays(p); await shot(p, '18-xem-youtube'); return h; }, p);
  await check('YT', 'Lọc danh mục Âm nhạc', async () => { const m = (await call('GET', '/youtube/popular?category=music')).items; ok(m.length > 3, `${m.length}`); await p.goto(`${WEB}/#/?category=music`); await wheel(p, card(p, m[0])); return `${m.length} video`; }, p);
}
async function search() {
  const p = await open('search'), q = 'karaoke diễm xưa';
  const r = (await call('GET', `/youtube/search?q=${encodeURIComponent(q)}&sort=relevance`)).items;
  await check('YT', 'Tìm kiếm hiện sẵn kết quả YouTube và phát được', async () => { await p.goto(`${WEB}/#/search?q=${encodeURIComponent(q)}`); await wheel(p, card(p, r[0])); await p.waitForTimeout(1200); await shot(p, '19-tim-kiem-youtube'); await tap(p, card(p, r[0])); return `${r.length} kết quả, ${await plays(p)}`; }, p);
}
await Promise.all([home(), search()]);
const v = browser.version(); await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL('../evidence/web-youtube.txt', import.meta.url), `Edge ${v}\n` + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`, [...hosts].filter((h) => !/youtube|google|ytimg|localhost|gstatic|ggpht|doubleclick/.test(h)).join()); process.exit(n === results.length ? 0 : 1);
