// Tự chuyển tiếp video dài, trong kho và YouTube. Tua gần cuối bằng video.currentTime rồi để video tự hết.
import { writeFileSync } from 'node:fs';
import { browser, call, check, ok, open, results, shot, tap, until, video, ytNearEnd, ytState } from './lib.mjs';
const own = (await call('GET', '/feed?limit=20')).items.filter((v) => v.kind === 'video');
// Trong trình duyệt tự động, YouTube ngắt luồng quanh giây 60 và không tải tiếp khi tua xa, nên mở trang xem bằng
// một video dưới 30 giây và để chạy hết. Video dài hơn 60 giây phải thử tay (xem docs/06-GIOI-HAN.md).
// Danh sách kết hợp không có video ngắn, nên nguồn phải thuộc kênh có cả video dài.
let first;
for (const v of (await call('GET', '/youtube/popular?kind=short')).items.filter((v) => v.durationS >= 8 && v.durationS < 30).sort((a, b) => a.durationS - b.durationS)) if ((await call('GET', `/youtube/related?kind=video&id=${v.id}`)).items.length) { first = v; break; }
if (!first) throw new Error('Hôm nay không có video nguồn phù hợp');
const near = (f) => f.evaluate(() => { const v = document.querySelector('video'); v.currentTime = v.duration - 2; });
const yt = (p) => p.frames().filter((f) => /youtube(-nocookie)?\.com\/embed\//.test(f.url()));
const runs = (p, not) => until(async () => { const f = yt(p); if (f.length !== 1) return; const s = await ytState(f[0]); return s && !s.ad && s.t > 0.7 && s.d > 5 && !s.paused && s.id !== not && { f: f[0], id: s.id }; }, 'YouTube phát', 40000);
const relatedYt = async (id, kind = '') => (await call('GET', `/youtube/related?id=${id}${kind}`)).items.map((v) => v.id);
async function mine() {
  const p = await open('kho', {}, `#/watch/${own[0].id}`), id = () => p.url().match(/watch\/([\w-]+)/)?.[1];
  await check('NEXT', 'Video trong kho: hết thì tự sang video liên quan, 2 lần liên tiếp', async () => { const seen = [id()]; for (let i = 0; i < 2; i++) { await until(async () => { const v = await video(p); return v?.t > 0.5 && !v.paused && v.d > 3; }, 'phát'); await p.waitForTimeout(500); await near(p); await until(() => !seen.includes(id()), 'đổi trang', 20000); seen.push(id()); } await until(async () => (await video(p))?.t > 0.3, 'video thứ ba phát'); ok(new Set(seen).size === 3, seen.join()); for (let i = 0; i < 2; i++) ok((await call('GET', `/videos/${seen[i]}/related?limit=24`)).items.some((v) => v.id === seen[i + 1] && v.reason === 'related'), 'video sau không liên quan'); await shot(p, '22-tu-chuyen-tiep-kho'); }, p);
  await check('NEXT', 'Tắt công tắc thì dừng ở cuối video, tải lại trang vẫn nhớ', async () => { await tap(p, p.getByRole('switch').first()); await p.waitForTimeout(500); await p.reload(); await p.waitForTimeout(500); await until(async () => (await video(p))?.t > 0.3, 'phát sau tải lại'); const a = id(); await near(p); await until(() => p.evaluate(() => document.querySelector('video').ended), 'hết video'); await p.waitForTimeout(3000); ok(id() === a, 'vẫn chuyển dù đã tắt'); }, p);
}
async function youtube() {
  const p = await open('youtube', {}, `#/youtube/${first.id}`), id = () => p.url().match(/youtube\/([\w-]+)/)?.[1];
  await check('NEXT', 'Trang xem YouTube: hết video thì tự sang video liên quan, giữ nguyên trình phát', async () => { const { f } = await runs(p), a = id(); await f.evaluate(() => { window.dau = 1; }); await f.evaluate(() => document.getElementById('movie_player').setPlaybackRate(2)); await until(() => id() !== a, 'đổi video', 75000); const s = await runs(p, a); ok((await relatedYt(a, '&kind=video')).includes(s.id), 'video sau không liên quan'); ok(s.id === id(), 'địa chỉ trang không khớp video'); ok(await s.f.evaluate(() => window.dau === 1), 'trình phát bị tạo lại'); await shot(p, '23-tu-chuyen-tiep-youtube'); return `${a} (${first.durationS} giây, chạy hết) → ${id()}`; }, p);
}
async function short() {
  const p = await open('ngan', {}, '#/shorts'), n = (await call('GET', '/feed?kind=short&limit=20')).items.length;
  await check('NEXT', 'Video ngắn YouTube: hết thì tự sang video ngắn liên quan', async () => { for (let i = 0; i < n; i++) { await until(async () => { const v = await video(p); return i ? true : v?.t > 0.3; }, 'video ngắn trong kho'); await p.keyboard.press('ArrowDown'); await p.waitForTimeout(900); } const a = await runs(p); await ytNearEnd(a.f); const b = await runs(p, a.id); ok((await relatedYt(a.id)).includes(b.id), 'video sau không liên quan'); return `${a.id} → ${b.id}`; }, p);
}
await Promise.all([mine(), youtube(), short()]);
const v = browser.version(); await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL('../evidence/web-next.txt', import.meta.url), `Edge ${v}\n` + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
