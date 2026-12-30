// Video ngắn YouTube trên trang Video ngắn, máy tính và điện thoại. Cần khóa API và Internet; không tốn lượt tìm.
import { writeFileSync } from 'node:fs';
import { browser, call, check, ok, open, results, shot, tap, until, video, WEB, ytState } from './lib.mjs';
const list = (await call('GET', '/youtube/popular?kind=short')).items, own = (await call('GET', '/feed?kind=short&limit=20')).items.length;
const embeds = (p) => p.frames().filter((f) => /youtube(-nocookie)?\.com\/embed\//.test(f.url()));
const playing = (p, not) => until(async () => { const f = embeds(p); if (f.length !== 1) return; const s = await ytState(f[0]); return s?.t > 0.7 && !s.ad && s.id && s.id !== not && s.id; }, 'video ngắn YouTube phát', 30000);
const next = (p) => tap(p, 'Video tiếp theo');
async function wide() {
  const p = await open('may-tinh', {}, '#/shorts'); let a;
  await check('SHORT', 'Máy tính: hết video trong kho thì sang YouTube', async () => { ok(list.length > 20, `chỉ có ${list.length}`); await until(async () => (await video(p))?.t > 0.3, 'video trong kho'); for (let i = 0; i < own; i++) { if (i < own - 1 || own === 1) await p.waitForTimeout(500); await p.keyboard.press('ArrowDown'); await p.waitForTimeout(700); } a = await playing(p); ok(!(await video(p)), 'video trong kho còn chạy ngầm'); await shot(p, '20-video-ngan-youtube'); return `${own} trong kho, ${list.length} YouTube`; }, p);
  await check('SHORT', 'Máy tính: bấm mũi tên sang video sau, chỉ một trình phát', async () => { await next(p); const b = await playing(p, a); await tap(p, 'Video trước'); ok(await playing(p, b) === a, 'không quay lại đúng video'); return `${a} → ${b} → ${a}`; }, p);
  await check('SHORT', 'Rời trang: video ngắn thu nhỏ và phát tiếp; đóng thì dừng hẳn', async () => { await tap(p, p.getByRole('button', { name: 'Cài đặt', exact: true }).first()); await p.waitForTimeout(900); ok(embeds(p).length === 1 && !(await ytState(embeds(p)[0])).paused, 'bị ngắt'); await tap(p, 'Đóng trình phát'); await until(() => embeds(p).length === 0, 'gỡ trình phát'); }, p);
}
// Không đặt deviceScaleFactor: Edge headless giả lập 2x vẽ iframe khác nguồn bằng nửa kích thước, trang trơn cũng vậy.
async function phone() {
  const p = await open('dien-thoai', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }, '#/shorts');
  const cdp = await p.context().newCDPSession(p), touch = (type, y) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x: 120, y }] });
  const swipe = async (from) => { await touch('touchStart', from); for (let y = from - 40; y >= from - 480; y -= 60) { await touch('touchMove', y); await p.waitForTimeout(16); } await touch('touchEnd'); };
  await check('SHORT', 'Điện thoại: vuốt trên dải tên và bấm nút đều chuyển video', async () => { await until(async () => (await video(p))?.t > 0.3, 'video trong kho'); for (let i = 0; i < own; i++) { await swipe(600); await p.waitForTimeout(900); } const a = await playing(p); await shot(p, '21-mobile-video-ngan-youtube'); const s = await p.getByRole('button', { name: 'Video tiếp theo' }).first().boundingBox(); await swipe(s.y + s.height / 2); const b = await playing(p, a); await next(p); await playing(p, b); }, p);
}
await Promise.all([wide(), phone()]);
const v = browser.version(); await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL('../evidence/web-shorts.txt', import.meta.url), `Edge ${v}\n` + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
