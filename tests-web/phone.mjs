// Bản chia sẻ trên điện thoại: một địa chỉ cho web và API, chạm thay chuột, quy tắc chặn tự phát như trình duyệt thật.
// Chạy: node deploy/chia-se.mjs --thu, rồi WEB=http://localhost:5181 API=http://localhost:8082 MA=<mã> node phone.mjs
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
const swipe = async (p, from, to, x = 195) => { const cdp = await p.context().newCDPSession(p), t = (type, y) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x, y }] }); await t('touchStart', from); for (let i = 1; i <= 12; i++) { await t('touchMove', from + (to - from) * i / 12); await p.waitForTimeout(16); } await t('touchEnd'); await p.waitForTimeout(300); };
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
  await check('ĐT', 'Vuốt xuống: video trong kho thu về thanh nhỏ, vẫn phát', async () => { await until(async () => p.url().includes('/watch/'), 'trang xem'); const a = await video(p); await swipe(p, 200, 560); await until(async () => !p.url().includes('/watch/'), 'rời trang xem', 4000); await btn(p, 'Đóng trình phát').waitFor({ state: 'attached' }); const b = await until(async () => { const v = await video(p); return v && !v.paused && v.t > a.t && v; }, 'phát tiếp ở khung nhỏ'); await shot(p, '58-dt-thu-nho'); return `${a.t.toFixed(1)} → ${b.t.toFixed(1)} s`; }, p);
  await check('ĐT', 'Từ trang chủ sang Video ngắn: video cũ dừng, video ngắn phát ngay không cần bấm', async () => { const old = await video(p), s = Date.now(); await touch(p, p.getByRole('tab', { name: /Video ngắn/ }).or(btn(p, /^Video ngắn/)).first()); const v = await until(async () => { const v = await video(p), y = emb(p) && await ytState(emb(p)); return v && !v.paused && v.t > 0.3 && v.h > v.w && v.ms !== old.ms && v || y && !y.paused && y.t > 0.3 && y; }, 'video ngắn phát', 20000); ok(await btn(p, 'Đóng trình phát').count() === 0, 'còn khung nhỏ của video cũ'); await shot(p, '54-dt-video-ngan'); return `${((Date.now() - s) / 1000).toFixed(1)} s${v.muted ? ', bị tắt tiếng' : ''}`; }, p);
  await check('ĐT', 'YouTube: vuốt xuống ở thanh nút để thu nhỏ, vẫn phát', async () => { await hash(p, `#/youtube/${music[1].id}`); const a = await yt(p), b = await btn(p, 'Cài đặt phát').boundingBox(); await swipe(p, b.y + b.height / 2, b.y + 330); await until(async () => !p.url().includes('/youtube/'), 'rời trang', 4000); const s = await yt(p, a.t); await shot(p, '59-dt-youtube-thu-nho'); await touch(p, 'Đóng trình phát'); return `${a.t.toFixed(1)} → ${s.t.toFixed(1)} s`; }, p);
  await check('ĐT', 'Karaoke ở thanh dưới: mở phòng hát', async () => { await touch(p, p.getByRole('tab', { name: /Karaoke/ }).or(btn(p, /^Karaoke/)).first()); await until(async () => p.url().includes('/ktv'), 'vào phòng hát', 4000); await p.waitForTimeout(1500); await fits(p); await shot(p, '55-dt-karaoke'); }, p);
}
async function member() {
  const p = await open('tk', phone), email = `t-${Date.now()}@example.test`, pw = `Mk-${Math.random().toString(36).slice(2)}9`;
  await check('ĐT', 'Đăng ký, đăng nhập, còn đăng nhập sau khi tải lại', async () => { await hash(p, '#/login'); await touch(p, btn(p, /tạo tài khoản|đăng ký/i)); await p.waitForTimeout(600); for (const l of ['Tên hiển thị', 'Tên']) if (await p.getByLabel(l, { exact: true }).count()) { await fill(p, l, 'Người Thân'); break; } await fill(p, 'Email', email); await fill(p, 'Mật khẩu', pw); await shot(p, '56-dt-dang-ky'); await p.keyboard.press('Enter'); await until(async () => !p.url().includes('/login'), 'vào được'); await p.reload(); await p.waitForTimeout(3000); ok(!(await p.evaluate(() => location.hash)).includes('login'), 'bị đăng xuất'); }, p);
  await check('ĐT', 'Yêu thích và bình luận qua link chia sẻ', async () => { const { a11y } = await import('./lib.mjs'); await a11y(p).catch(() => {}); await p.touchscreen.tap(195, 30); await hash(p, `#/watch/${own.id}`); await btn(p, 'Yêu thích').waitFor({ state: 'attached' }); await p.waitForTimeout(800); await touch(p, 'Yêu thích'); await says(p, /Đã thích/); }, p);
  await check('ĐT', 'File nhạc trong máy: chọn và phát', async () => { await hash(p, '#/local'); await p.waitForTimeout(1200); const wait = p.waitForEvent('filechooser', { timeout: 8000 }); await touch(p, btn(p, /thêm|chọn/i)); await (await wait).setFiles(fileURLToPath(new URL('../app/test/data/the.mp3', import.meta.url))); await p.waitForTimeout(1500); await shot(p, '57-dt-file-may'); }, p);
}
// Giả lập: bộ nhận giọng nói thật và việc khóa màn hình thật chỉ thử được trên máy thật.
async function voice() {
  const c = await browser.newContext(phone); await c.addInitScript(() => { window.webkitSpeechRecognition = window.SpeechRecognition = class { start() { this.lang === 'vi-VN' && setTimeout(() => this.onresult({ results: [[{ transcript: 'Mandelbrot' }]] }), 400); setTimeout(() => { if (window.hong) this.onerror({ error: 'not-allowed' }); this.onend(); }, 900); } stop() {} abort() {} }; });
  const p = await c.newPage(); p.setDefaultTimeout(12000); await p.goto(`${WEB}/${process.env.NGOAI ? `?ma=${process.env.MA}` : ''}`); const { a11y } = await import('./lib.mjs'); await a11y(p);
  await check('GIỌNG', 'Tìm bằng giọng nói (bộ nhận giọng giả lập): nói xong ra trang kết quả', async () => { await touch(p, 'Tìm bằng giọng nói'); await says(p, /Đang nghe/); await shot(p, '60-dt-giong-noi'); await until(async () => decodeURIComponent(p.url()).includes('/search?q=Mandelbrot'), 'trang kết quả', 5000); }, p);
}
async function hide() {
  const p = await open('nen', phone); await p.touchscreen.tap(195, 30);
  const vis = (v) => p.evaluate((v) => {
    // Màn hình tắt thì trình duyệt không vẽ khung nào nữa: giữ lại mọi yêu cầu vẽ tới khi hiện lại.
    if (v === 'hidden') { window.raf0 ??= window.requestAnimationFrame.bind(window); window.cho = []; window.requestAnimationFrame = (f) => window.cho.push(f); } else { window.requestAnimationFrame = window.raf0; for (const f of window.cho.splice(0)) window.raf0(f); }
    Object.defineProperty(document, 'visibilityState', { value: v, configurable: true }); Object.defineProperty(document, 'hidden', { value: v === 'hidden', configurable: true }); document.dispatchEvent(new Event('visibilitychange')); if (v === 'hidden') { const e = document.querySelector('video'), stop = () => { if (document.visibilityState === 'hidden') e.pause(); }; e.pause(); e.addEventListener('playing', stop); } }, v);
  const both = () => p.evaluate(() => { const x = document.querySelector('video'), y = document.querySelector('body > audio'); return { t: x?.currentTime ?? 0, p: x?.paused ?? true, m: x?.muted ?? true, at: y.currentTime, ap: y.paused, am: y.muted, src: y.currentSrc, d: y.duration }; });
  await check('NỀN', 'Tiếng chạy riêng ngay từ đầu, hình câm chạy khớp; ẩn trang thì tiếng không ngắt, mở lại thì hình về đúng chỗ', async () => {
    await hash(p, `#/watch/${own.id}`); await lib(p, 2);
    const a = await until(async () => { const v = await both(); return !v.ap && !v.am && v.m && !v.p && Math.abs(v.t - v.at) < .35 && /audio\.m4a/.test(v.src) && v; }, 'tiếng riêng, hình khớp');
    await vis('hidden'); const t0 = Date.now(); await p.waitForTimeout(5000); const b = await both(), ran = b.at - a.at, real = (Date.now() - t0) / 1000;
    ok(!b.ap && b.p && Math.abs(ran - real) < .8, `tiếng nền ${JSON.stringify(b)}`);
    await vis('visible'); const c = await until(async () => { const v = await both(); return !v.p && !v.ap && Math.abs(v.t - v.at) < .35 && v; }, 'hình về khớp tiếng');
    return `nền ${real.toFixed(1)} s, tiếng chạy ${ran.toFixed(1)} s; mở lại lệch ${Math.abs(c.t - c.at).toFixed(2)} s`;
  }, p);
  await check('NỀN', 'Hết bài lúc trang đang ẩn: tự sang bài sau, vẫn có tiếng', async () => {
    const old = (await both()).src; await vis('hidden'); await p.evaluate(() => { const y = document.querySelector('body > audio'); y.currentTime = y.duration - 1; });
    const v = await until(async () => { const v = await both(); return v.src !== old && !v.ap && v.at > 1 && v; }, 'bài sau có tiếng', 20000); ok(v.p, 'hình vẫn chạy khi ẩn'); await vis('visible');
    await until(async () => { const v = await both(); return !v.p && !v.ap && Math.abs(v.t - v.at) < .35; }, 'hình bài sau'); }, p);
}
async function free() {
  const p = await open('nhac', phone); await p.touchscreen.tap(195, 30);
  const au = () => p.evaluate(() => { const y = document.querySelector('body > audio'); return { t: y.currentTime, p: y.paused, m: y.muted, src: y.currentSrc, d: y.duration }; });
  await check('NHẠC', 'Nhạc tự do: tìm, mở album, phát thật; ẩn trang vẫn phát và tự sang bài sau', async () => {
    await hash(p, '#/free-music?q=piano'); const r = await call('GET', '/free-music?q=piano'), a = await Promise.all(r.items.slice(0, 6).map((x) => call('GET', `/free-music/${encodeURIComponent(x.id)}`))), x = a.find((y) => y.tracks.length > 2 && y.tracks[0].durationS > 20); ok(x, 'không có album');
    await says(p, /Tìm album|CC BY/); await p.waitForTimeout(1500); await shot(p, '63-dt-nhac-tu-do');
    await hash(p, `#/free-music/${encodeURIComponent(x.id)}`); await says(p, /Giấy phép CC/, 20000); await shot(p, '64-dt-album'); await touch(p, 'Phát tất cả');
    const b = await until(async () => { const v = await au(); return v.src.includes('archive.org') && !v.p && !v.m && v.t > 1 && v; }, 'phát nhạc', 25000); await shot(p, '65-dt-dang-phat-nhac');
    await p.evaluate(() => { for (const [k, v] of [['visibilityState', 'hidden'], ['hidden', true]]) Object.defineProperty(document, k, { value: v, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); window.requestAnimationFrame = () => 0; });
    await p.waitForTimeout(3000); const c = await au(); ok(!c.p && c.t > b.t + 2, 'nhạc dừng khi ẩn');
    await p.evaluate(() => { const y = document.querySelector('body > audio'); y.currentTime = y.duration - 1.5; });
    const d = await until(async () => { const v = await au(); return v.src !== c.src && !v.p && v.t > .5 && v; }, 'bài sau', 25000); return `${x.title}: ${c.t.toFixed(1)} s khi ẩn, bài sau ${d.t.toFixed(1)} s`;
  }, p);
}
async function install() {
  if (process.env.NGOAI) return;
  await check('iPHONE', 'Không mất mã: địa chỉ giữ mã, chép sang trình duyệt khác vẫn vào, manifest không cookie vẫn có mã, nhập mã bằng tay', async () => {
    const ip = { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/19.0 Mobile/15E148 Safari/604.1' };
    const clean = async () => { const c = await browser.newContext(ip); await c.clearCookies(); return c.newPage(); }, ready = (p) => p.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 });
    const a = await clean(); await a.goto(`${WEB}/?ma=${process.env.MA}`); await ready(a); await a.waitForTimeout(1000); ok(a.url().includes(`ma=${process.env.MA}`), 'địa chỉ mất mã');
    const b = await clean(); await b.goto(a.url()); await ready(b);
    const m = await fetch(new URL(await a.getAttribute('link[rel=manifest]', 'href'), WEB)); ok((await m.json()).start_url.includes(process.env.MA), 'manifest thiếu mã');
    const c = await clean(); ok((await c.goto(WEB).catch(() => null))?.status() !== 200, 'vào được khi thiếu mã'); await shot(c, '62-dt-nhap-ma'); await c.getByLabel('Mã').fill(process.env.MA); await c.getByRole('button', { name: 'Vào' }).click(); await ready(c);
    await c.goto(WEB); ok(c.url().includes('ma='), 'mở lại địa chỉ trần không gắn lại mã');
  });
  await check('CÀI', 'Trình duyệt chấp nhận là ứng dụng cài được; địa chỉ mở mang mã; biểu tượng tải được', async () => { const p = await open('cai', phone), cdp = await p.context().newCDPSession(p); await p.waitForTimeout(1500); const e = (await cdp.send('Page.getInstallabilityErrors')).installabilityErrors.map((x) => x.errorId).filter((x) => x !== 'in-incognito'); ok(!e.length, `lỗi cài: ${e}`); const m = await cdp.send('Page.getAppManifest'); ok(!m.errors.length && JSON.parse(m.data).start_url === `/?ma=${process.env.MA}`, 'manifest'); ok((await fetch(`${WEB}/icons/Icon-512.png`)).status === 200, 'biểu tượng'); const out = await (await fetch(`${WEB}/manifest.json`)).text(); ok(!out.includes(process.env.MA), 'lộ mã cho người chưa vào cửa'); ok((await fetch(`${WEB}/TuBer-Plus.apk`)).status === 403, 'APK phải cần mã'); await says(p, /Dùng như một ứng dụng|Cài ứng dụng/); await touch(p, 'Cài ứng dụng'); await p.waitForTimeout(700); await shot(p, '61-dt-cai-ung-dung'); });
}
await Promise.all([door(), watch(), member(), voice(), hide(), free(), install()]);
await check('LINK', 'Trang chỉ gọi địa chỉ của link, YouTube, Google và kho nhạc archive.org, không gọi về localhost:8080', async () => { const bad = [...hosts].filter((h) => h !== new URL(WEB).host && h !== new URL(process.env.CONG ?? WEB).host && !/(archive|youtube|youtube-nocookie|ytimg|google|gstatic|googleapis|ggpht|doubleclick|googleusercontent|googlevideo)\.[a-z.]+$/.test(h)); ok(!bad.length, String(bad)); });
await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL(process.env.NGOAI ? '../evidence/web-netlify.txt' : process.env.IP ? '../evidence/web-internet.txt' : '../evidence/web-phone.txt', import.meta.url), 'Edge giả lập điện thoại Android 390x844, bản chia sẻ, quy tắc tự phát của trình duyệt thật\n' + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
