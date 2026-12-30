// Kiểm thử bản web đã build trên trình duyệt thật. Cần backend (có dữ liệu mẫu) và máy chủ web đang chạy.
import { rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { a11y, account, API, browser, btn, call, ctl, menu, tap, check, errors, fill, hosts, login, ok, open, results, run, shot, until, video, WEB } from './lib.mjs';
const feed = (await call('GET', '/feed?limit=24')).items, find = (t) => feed.find((v) => v.title.startsWith(t));
const mandel = find('Mandelbrot'), conway = find('Trò chơi');
ok(mandel && conway, 'Thiếu dữ liệu mẫu, chạy scripts/seed.mjs trước');

async function desktop() {
  const p = await open('desktop'), step = (t, n, f) => check(t, n, f, p);
  await step('T01', 'Trang chủ desktop: 14 mục thanh bên và lưới video', async () => { for (const n of ['Trang chủ', 'Hát Karaoke', 'Video ngắn', 'Khám phá', 'Kênh theo dõi', 'Nhạc', 'File trên máy', 'Hàng đợi', 'Lịch sử', 'Playlist', 'Video yêu thích', 'Video đã tải lên', 'Thư viện cá nhân', 'Cài đặt']) await btn(p, n).waitFor(); await p.waitForTimeout(1200); await shot(p, '01-trang-chu'); });
  await p.goto(`${WEB}/#/watch/${mandel.id}`);
  await step('T04', 'Phát HLS', async () => { await until(async () => { const v = await video(p); return v && !v.paused && v.t > 1; }, 'video chạy'); const v = await video(p); ok(v.n === 1, 'phải có đúng 1 thẻ video'); await shot(p, '02-xem-video'); return `${v.w}x${v.h}, dài ${v.d.toFixed(1)} s`; });
  await step('T04', 'Bật phụ đề tiếng Việt', async () => { await ctl(p, 'Phụ đề'); await menu(p, 'Tiếng Việt'); return `câu hiện: "${await until(async () => (await video(p)).tracks.find((t) => t.mode === 'showing' && t.cue)?.cue, 'có câu phụ đề')}"`; });
  await step('T04', 'Đổi chất lượng sang 360p', async () => { await ctl(p, 'Cài đặt phát'); await menu(p, /360p/); await until(async () => (await video(p)).h === 360, 'khung hình 360p'); });
  await step('T04', 'Đổi tốc độ 1.5x', async () => { await ctl(p, 'Cài đặt phát'); await menu(p, /1[.,]5/); await until(async () => (await video(p)).rate === 1.5, 'tốc độ 1.5'); });
  await step('T05', 'Media Session có tiêu đề và trạng thái', async () => { const v = await video(p); ok(v.ms === mandel.title && v.state === 'playing', JSON.stringify(v)); return v.ms; });
  await step('T06', 'Hình trong hình', async () => { await ctl(p, 'Mở cửa sổ nổi'); await until(async () => (await video(p)).pip, 'vào PiP'); await p.evaluate(() => document.exitPictureInPicture()); await until(async () => !(await video(p)).pip, 'thoát PiP'); });
  await step('T04', 'Toàn màn hình phủ kín', async () => { await ctl(p, 'Toàn màn hình'); await until(() => p.evaluate(() => { const b = document.querySelector('video')?.getBoundingClientRect(); /* thẻ video vắng mặt một khung hình khi đổi khung */ return b && b.width >= innerWidth - 2 && b.height >= innerHeight - 2; }), 'video phủ kín cửa sổ'); await shot(p, '09-toan-man-hinh'); await ctl(p, 'Thoát toàn màn hình'); await btn(p, 'Trang chủ').waitFor({ state: 'attached' }); });
  await step('T04', 'Mini player giữ phát khi sang trang khác', async () => { const a = await video(p); if (a.paused) await p.evaluate(() => document.querySelector('video').play()); const t = (await video(p)).t; await tap(p, 'Khám phá'); await until(async () => { const v = await video(p); return v && v.n === 1 && !v.paused && v.t !== t; }, 'vẫn phát'); await btn(p, 'Đóng trình phát').waitFor(); await shot(p, '03-mini-player'); });
  await step('T03', 'Tìm không dấu', async () => { await p.goto(`${WEB}/#/search?q=tro%20choi`); await p.getByRole('button', { name: /Trò chơi sự sống/ }).first().waitFor({ state: 'attached' }); await p.waitForTimeout(800); await shot(p, '04-tim-kiem'); });
  await p.context().close();
}

async function user() {
  const u = await account('Máy Một'), p = await open('user'), step = (t, n, f) => check(t, n, f, p);
  await step('T15', 'Đăng nhập bằng bàn phím qua giao diện', () => login(p, u));
  await p.goto(`${WEB}/#/watch/${conway.id}`);
  await step('T15', 'Thích và theo dõi được lưu ở máy chủ', async () => { await btn(p, /Yêu thích$/).waitFor(); await tap(p, p.getByRole('button', { name: 'Yêu thích', exact: true })); await tap(p, p.getByRole('button', { name: 'Theo dõi', exact: true })); await until(async () => { const v = await call('GET', `/videos/${conway.id}`, null, u.token); return v.liked && v.channel.subscribed; }, 'máy chủ ghi nhận', 15000, 700); });
  await step('T15', 'Gửi bình luận qua giao diện', async () => { const c = `Bình luận tự động ${Date.now()}`; await p.mouse.move(600, 600); await p.mouse.wheel(0, 500); await p.waitForTimeout(600); await fill(p, /Viết bình luận/, c); await tap(p, /Gửi/); await until(async () => (await call('GET', `/videos/${conway.id}/comments?limit=50`)).items.some((x) => x.body === c || x.text === c), 'bình luận trên máy chủ', 15000, 700); });
  await step('T15', 'Xem tiếp ở thiết bị thứ hai', async () => {
    await until(async () => (await video(p))?.t > 12, 'xem quá 12 giây', 30000);
    const at = await until(async () => (await call('GET', '/me/history', null, u.token)).items.find((x) => x.id === conway.id), 'có trong lịch sử', 15000, 1000);
    const q = await open('máy hai', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }); await login(q, u); await q.goto(`${WEB}/#/watch/${conway.id}`);
    const v = await until(async () => { const x = await video(q); return x && x.t > 5 && x; }, 'thiết bị hai tua tới chỗ cũ'); await q.context().close(); return `thiết bị hai bắt đầu từ khoảng ${v.t.toFixed(0)} s (${at ? 'có lịch sử' : ''})`;
  });
  const f = join(tmpdir(), `tuber-up-${Date.now()}.mp4`);
  await step('T04', 'Tải video lên qua giao diện, chuyển mã rồi phát', async () => {
    await run('ffmpeg', ['-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=25', '-f', 'lavfi', '-i', 'sine=440', '-t', '6', '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac', f]);
    await p.goto(`${WEB}/#/upload`); const c = p.waitForEvent('filechooser'); await tap(p, /Chọn file video/); await (await c).setFiles(f);
    const title = `Tải lên tự động ${Date.now()}`; const tf = p.getByLabel(/Tiêu đề/).first(); await tap(p, tf); await p.waitForTimeout(150); await tf.press('Control+A'); await tf.pressSequentially(title);
    const box = p.getByRole('checkbox', { name: /Tôi xác nhận/ }); await p.mouse.move(550, 500); await p.mouse.wheel(0, 900); await p.waitForTimeout(500); await tap(p, box); await tap(p, p.getByRole('button', { name: 'Tải lên', exact: true }).last());
    const mine = await until(async () => (await call('GET', '/me/videos', null, u.token)).items.find((x) => x.title === title && x.status === 'ready'), 'video sẵn sàng', 60000, 1500);
    await p.goto(`${WEB}/#/watch/${mine.id}`); await until(async () => { const v = await video(p); return v && Math.abs(v.d - 6) < 0.5 && v.t > 0.5; }, 'phát video vừa tải'); await call('DELETE', `/videos/${mine.id}`, null, u.token);
  });
  rmSync(f, { force: true });
  await step('T01', 'Giao diện sáng', async () => { await p.goto(`${WEB}/#/settings`); const sang = () => p.evaluate(() => { const e = [...document.querySelectorAll('flt-semantics')].find((x) => x.getAttribute('aria-label') === 'Sáng' || x.textContent.trim() === 'Sáng'); const c = e?.closest('[aria-checked],[aria-selected],[aria-current]') ?? e; return [c?.getAttribute('aria-checked'), c?.getAttribute('aria-selected'), c?.getAttribute('aria-current')].includes('true'); }); await tap(p, p.getByText('Sáng', { exact: true }).first()); await until(sang, 'chọn Sáng'); await p.waitForTimeout(800); await shot(p, '05-giao-dien-sang'); await p.reload(); await a11y(p); await until(sang, 'nhớ lựa chọn sau khi tải lại', 5000); });
  await step('T15', 'Tải lại trang vẫn đăng nhập', async () => { await p.goto(`${WEB}/#/library`); await p.waitForTimeout(1500); ok(await p.getByText(/Đăng nhập để dùng/).count() === 0, 'bị đăng xuất'); });
  await p.context().close();
}

async function mobile() {
  const p = await open('mobile', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 }), step = (t, n, f) => check(t, n, f, p);
  await step('T02', 'Khổ điện thoại: 5 mục điều hướng dưới', async () => { for (const n of ['Trang chủ', 'Video ngắn', 'Tìm kiếm', 'Thư viện', 'Cá nhân']) { const b = await p.getByRole('tab', { name: new RegExp(n) }).or(p.getByRole('button', { name: new RegExp(n) })).first().boundingBox(); ok(b && b.y > 740, `${n} không nằm ở đáy`); } await p.waitForTimeout(1000); await shot(p, '06-mobile-trang-chu'); });
  await step('T02', 'Trang xem trên điện thoại', async () => { await p.goto(`${WEB}/#/watch/${mandel.id}`); await until(async () => (await video(p))?.t > 1, 'phát'); await shot(p, '07-mobile-xem'); });
  await step('T02', 'Video ngắn 9:16, vuốt sang video sau', async () => { await p.goto(`${WEB}/#/shorts`); await p.waitForTimeout(900); if (await btn(p, 'Phát video ngắn này').count()) await tap(p, 'Phát video ngắn này'); const a = await until(async () => { const v = await video(p); return v && v.h > v.w && v.t > 0.5 && v; }, 'video dọc phát'); await shot(p, '08-mobile-video-ngan'); const cdp = await p.context().newCDPSession(p), touch = (type, y) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x: 195, y }] }); await touch('touchStart', 600); for (let y = 560; y >= 160; y -= 40) { await touch('touchMove', y); await p.waitForTimeout(16); } await touch('touchEnd'); await until(async () => { const v = await video(p); return v && v.ms !== a.ms && !v.paused; }, 'sang video sau'); ok((await video(p)).n === 1, 'còn video cũ chạy ngầm'); });
  await p.context().close();
}

const yt = (await call('GET', '/youtube/status')).enabled; // bật YouTube: trang chủ tải ảnh từ i.ytimg.com, phông emoji từ fonts.gstatic.com
const only = process.env.ONLY?.split(',');
await Promise.all(Object.entries({ desktop, user, mobile }).filter(([n]) => !only || only.includes(n)).map(([, f]) => f()));
await check('T09', 'Chỉ kết nối tới máy chủ của ứng dụng', async () => { const extra = [...hosts].filter((h) => ![new URL(WEB).host, new URL(API).host, ...(yt ? ['i.ytimg.com', 'fonts.gstatic.com'] : [])].includes(h)); ok(!extra.length, `máy chủ lạ: ${extra}`); return [...hosts].join(', '); });
await check('T16', 'Không có lỗi JavaScript trong console', async () => ok(!errors.length, errors.slice(0, 5).join(' || ')));
const v = browser.version(); await browser.close();
const bad = results.filter((r) => !r.ok).length;
writeFileSync(new URL('../evidence/web-e2e.txt', import.meta.url), `Trình duyệt: ${process.env.CHANNEL ?? 'msedge'} ${v} (headless)\n${results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.t} ${r.name} (${r.ms} ms)${r.note ? ` — ${r.note}` : ''}`).join('\n')}\nTổng: ${results.length - bad}/${results.length} đạt\n`);
console.log(`Tổng: ${results.length - bad}/${results.length}`); process.exit(bad ? 1 : 0);
