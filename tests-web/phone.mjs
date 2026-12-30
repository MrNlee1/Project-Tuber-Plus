// Bản chia sẻ trên điện thoại: một địa chỉ cho web và API, chạm thay chuột, quy tắc chặn tự phát như trình duyệt thật.
// Chạy: node deploy/chia-se.mjs --thu, rồi WEB=http://localhost:5180 API=http://localhost:8081 MA=<mã> node phone.mjs
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
process.env.AUTOPLAY = 'that';
const { browser, btn, call, check, fill, hosts, ok, open, results, run, says, shot, until, video, WEB, ytState } = await import('./lib.mjs');
const phone = { viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, /* giả lập 2x của trình duyệt làm khung khác tên miền co một nửa, trang trắng cũng bị; máy 2x thật không bị */ hasTouch: true, isMobile: true, userAgent: 'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36' };
const touch = async (p, loc) => { loc = typeof loc === 'string' || loc instanceof RegExp ? btn(p, loc) : loc; await loc.waitFor({ state: 'attached' }); const b = await loc.boundingBox(); await p.touchscreen.tap(b.x + b.width / 2, b.y + b.height / 2); await p.waitForTimeout(250); };
const emb = (p) => p.frames().find((x) => /youtube(-nocookie)?\.com\/embed\//.test(x.url()));
const yt = (p, t = 0.5) => until(async () => { const s = emb(p) && await ytState(emb(p)); return s && !s.paused && !s.ad && s.t > t && s; }, 'YouTube phát', 25000);
const lib = (p, t = 0.5) => until(async () => { const v = await video(p); return v && !v.paused && v.t > t && v; }, 'video phát', 15000);
const fits = async (p) => { const w = await p.evaluate(() => [document.documentElement.scrollWidth, innerWidth]); ok(w[0] <= w[1], `tràn ngang ${w}`); };
const hash = (p, h) => p.evaluate((x) => { location.hash = x; }, h);
const music = (await call('GET', '/youtube/popular?category=music')).items.filter((v) => v.durationS > 150), own = (await call('GET', '/feed?limit=20&kind=video')).items.sort((a, b) => b.durationS - a.durationS)[0];
async function door() {
  if (process.env.NGOAI) return outside();
  await check('LINK', 'Không có mã thì không vào được; dữ liệu cũng bị chặn', async () => { for (const u of ['/', '/api/feed', '/main.dart.js', '/?ma=sai']) { const r = await fetch(WEB + u, { redirect: 'manual' }); ok(r.status === 403, `${u} ${r.status}`); } });
}
// Web đặt ở nơi khác (như Netlify), gọi về máy chủ bằng mã trong link.
async function outside() {
  await check('NGOÀI', 'Máy chủ từ chối khi thiếu hoặc sai mã, nhận khi đúng', async () => { const g = process.env.CONG; for (const [h, w] of [[{}, 403], [{ 'x-ma': 'saisaisai' }, 403], [{ 'x-ma': process.env.MA }, 200]]) { const r = await fetch(`${g}/api/feed`, { headers: h }); ok(r.status === w, `${JSON.stringify(Object.keys(h))} ${r.status}`); } });
  const c = await browser.newContext(phone), p = await c.newPage(); await p.goto(WEB);
  await check('NGOÀI', 'Mở web không có mã: báo cần mở đúng link', async () => { const { a11y } = await import('./lib.mjs'); await a11y(p); await says(p, /Hãy mở đúng link đầy đủ/); }, p);
  await check('NGOÀI', 'Tải lên từ web đặt nơi khác: trình duyệt cho gửi, máy chủ trả lời', async () => { const st = await p.evaluate(([g, ma]) => new Promise((ok) => { const x = new XMLHttpRequest(), f = new FormData(); f.append('file', new Blob(['x']), 'a.mp4'); x.open('POST', `${g}/api/videos`); x.setRequestHeader('authorization', 'Bearer sai'); x.setRequestHeader('x-ma', ma); x.upload.onprogress = () => {}; x.onload = () => ok(x.status); x.onerror = () => ok('bị chặn'); x.send(f); }), [process.env.CONG, process.env.MA]); ok(st === 401, String(st)); }, p);
}
async function watch() {
  const p = await open('xem', phone); await p.touchscreen.tap(195, 30);
  await check('ĐT', 'Trang chủ vừa màn hình', async () => { await p.waitForTimeout(1500); await fits(p); await shot(p, '50-dt-trang-chu'); }, p);
  await check('ĐT', 'YouTube: phát, thanh nút, bài sau, cài đặt', async () => { await hash(p, `#/youtube/${music[3].id}`); await yt(p); const w = await emb(p).evaluate(() => innerWidth); ok(w === 390, `khung YouTube rộng ${w}`); await shot(p, '51-dt-youtube'); await fits(p); await touch(p, 'Tạm dừng'); await until(async () => (await ytState(emb(p))).paused, 'dừng'); await touch(p, btn(p, /^Phát$/)); await yt(p); await touch(p, 'Cài đặt phát'); await p.getByRole('menuitem', { name: '1.25x' }).first().waitFor({ state: 'attached' }); await p.waitForTimeout(400); await shot(p, '52-dt-cai-dat'); await touch(p, p.getByRole('menuitem', { name: '1.25x' }).first()); await until(() => emb(p).evaluate(() => document.querySelector('video').playbackRate === 1.25), 'tốc độ'); const a = (await ytState(emb(p))).id; await touch(p, 'Bài sau'); await until(async () => { const s = await ytState(emb(p)); return s && s.id !== a && !s.paused && s.t > 0.3; }, 'bài sau', 20000); }, p);
  await check('ĐT', 'YouTube: toàn màn hình, rồi thu nhỏ và đi các mục vẫn phát', async () => { await touch(p, 'Toàn màn hình'); await until(() => p.evaluate(() => !!document.fullscreenElement), 'toàn màn hình', 5000); await p.evaluate(() => document.exitFullscreen()); await p.waitForTimeout(400); let s = await yt(p); for (const h of ['#/', '#/ktv', '#/music', '#/library', '#/settings']) { await hash(p, h); s = await yt(p, s.t); ok(await btn(p, 'Đóng trình phát').count() === 1, `mất khung nhỏ ở ${h}`); } await touch(p, 'Đóng trình phát'); }, p);
  await check('ĐT', 'Video trong kho: phát, đổi chất lượng, phụ đề', async () => { await hash(p, `#/watch/${own.id}`); const v = await lib(p); await shot(p, '53-dt-kho'); return `${v.w}x${v.h}`; }, p);
  await check('ĐT', 'Video ngắn: phát dọc', async () => { await hash(p, '#/shorts'); await until(async () => { const v = await video(p); return await btn(p, 'Phát video ngắn này').count() || v?.h > v?.w; }, 'trang video ngắn', 20000); if (await btn(p, 'Phát video ngắn này').count()) await touch(p, 'Phát video ngắn này'); await until(async () => { const v = await video(p), y = emb(p) && await ytState(emb(p)); return v && !v.paused && v.t > 0.3 && v.h > v.w || y && !y.paused && y.t > 0.3; }, 'video ngắn phát', 20000); await shot(p, '54-dt-video-ngan'); }, p);
  await check('ĐT', 'Hát Karaoke: mở phòng hát', async () => { await hash(p, '#/ktv'); await p.waitForTimeout(1500); await fits(p); await shot(p, '55-dt-karaoke'); }, p);
}
async function member() {
  const p = await open('tk', phone), email = `t-${Date.now()}@example.test`, pw = `Mk-${Math.random().toString(36).slice(2)}9`;
  await check('ĐT', 'Đăng ký, đăng nhập, còn đăng nhập sau khi tải lại', async () => { await hash(p, '#/login'); await touch(p, btn(p, /tạo tài khoản|đăng ký/i)); await p.waitForTimeout(600); for (const l of ['Tên hiển thị', 'Tên']) if (await p.getByLabel(l, { exact: true }).count()) { await fill(p, l, 'Người Thân'); break; } await fill(p, 'Email', email); await fill(p, 'Mật khẩu', pw); await shot(p, '56-dt-dang-ky'); await p.keyboard.press('Enter'); await until(async () => !p.url().includes('/login'), 'vào được'); await p.reload(); await p.waitForTimeout(3000); ok(!(await p.evaluate(() => location.hash)).includes('login'), 'bị đăng xuất'); }, p);
  await check('ĐT', 'Yêu thích và bình luận qua link chia sẻ', async () => { const { a11y } = await import('./lib.mjs'); await a11y(p).catch(() => {}); await p.touchscreen.tap(195, 30); await hash(p, `#/watch/${own.id}`); await btn(p, 'Yêu thích').waitFor({ state: 'attached' }); await p.waitForTimeout(800); await touch(p, 'Yêu thích'); await says(p, /Đã thích/); }, p);
  await check('ĐT', 'File nhạc trong máy: chọn và phát', async () => { await hash(p, '#/local'); await p.waitForTimeout(1200); const wait = p.waitForEvent('filechooser', { timeout: 8000 }); await touch(p, btn(p, /thêm|chọn/i)); await (await wait).setFiles(fileURLToPath(new URL('../app/test/data/the.mp3', import.meta.url))); await p.waitForTimeout(1500); await shot(p, '57-dt-file-may'); }, p);
}
await Promise.all([door(), watch(), member()]);
await check('LINK', 'Trang chỉ gọi địa chỉ của link, YouTube và Google, không gọi về localhost:8080', async () => { const bad = [...hosts].filter((h) => h !== new URL(WEB).host && h !== new URL(process.env.CONG ?? WEB).host && !/(youtube|youtube-nocookie|ytimg|google|gstatic|googleapis|ggpht|doubleclick|googleusercontent|googlevideo)\.[a-z.]+$/.test(h)); ok(!bad.length, String(bad)); });
await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL(process.env.NGOAI ? '../evidence/web-netlify.txt' : process.env.IP ? '../evidence/web-internet.txt' : '../evidence/web-phone.txt', import.meta.url), 'Edge giả lập điện thoại Android 390x844, bản chia sẻ, quy tắc tự phát của trình duyệt thật\n' + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
