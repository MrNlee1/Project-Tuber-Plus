// Bộ phát chung, Mini Player, hàng đợi, file trên máy, đồng bộ khi mất mạng. Phần YouTube cần khóa API và Internet; không tốn lượt tìm.
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { a11y, account, API, browser, btn, call, check, fill, login, menu, ok, open, results, run, says, shot, tap, until, video, WEB, ytState } from './lib.mjs';
const own = (await call('GET', '/feed?limit=20&kind=video')).items, on = (await call('GET', '/youtube/status')).enabled;
const embeds = (p) => p.frames().filter((f) => /youtube(-nocookie)?\.com\/embed\//.test(f.url()));
const go = (p, path) => p.evaluate((x) => { location.hash = x; }, path);
const only = process.env.ONLY?.split(',');

async function engine() {
  const p = await open('bo-phat', {}, `#/watch/${own[0].id}`);
  await check('PE', 'Đổi 10 trang nhanh khi đang phát: vẫn một video, phát liền mạch', async () => {
    await until(async () => (await video(p))?.t > 1, 'phát'); const a = await video(p), t0 = Date.now();
    await p.evaluate(() => { window.mo = 0; document.querySelector('video').addEventListener('loadstart', () => window.mo++); });
    for (const x of ['/', '/history', '/queue', '/settings', '/likes', '/library', '/music', '/local', '/me', '/playlists']) { await go(p, x); await p.waitForTimeout(250); }
    await p.waitForTimeout(700); const b = await video(p), wall = (Date.now() - t0) / 1000; ok(b.n === 1 && !b.paused && b.ms === a.ms, JSON.stringify(b)); ok(await p.evaluate(() => window.mo) === 0, 'luồng bị mở lại'); ok(b.t > a.t && b.t - a.t > wall * 0.5, `chỉ tiến ${(b.t - a.t).toFixed(1)} s trong ${wall.toFixed(1)} s`);
    await shot(p, '22-mini-goc-phai'); return `tiến ${(b.t - a.t).toFixed(1)} s trong ${wall.toFixed(1)} s, không nạp lại`;
  }, p);
  await check('MP', 'Mini Player ở góc dưới bên phải', async () => { const b = await p.evaluate(() => { const r = document.querySelector('video').getBoundingClientRect(); return { r: innerWidth - r.right, b: innerHeight - r.bottom, w: r.width, h: r.height }; }); ok(b.r < 40 && b.b < 100 && b.w > 300, JSON.stringify(b)); return `${b.w.toFixed(0)}x${b.h.toFixed(0)}`; }, p);
  await check('FS', 'Vào ra toàn màn hình 5 lần: không nạp lại, không lùi vị trí', async () => { await go(p, `/watch/${own[0].id}`); await p.waitForTimeout(700); let t = (await video(p)).t; for (let i = 0; i < 10; i++) { await p.keyboard.press('f'); await p.waitForTimeout(350); } await p.waitForTimeout(500); const v = await video(p); ok(v.n === 1 && v.t > t && !v.paused, JSON.stringify(v)); ok(await p.evaluate(() => window.mo) === 0, 'luồng bị mở lại'); }, p);
  await check('SUB', 'Phụ đề tắt sẵn khi mở video', async () => ok(!(await video(p)).tracks.some((t) => t.mode === 'showing'), 'phụ đề tự bật'), p);
  await check('PE', 'Bấm nhanh qua 6 video: chỉ video cuối phát', async () => { for (let i = 0; i < 6; i++) { await go(p, `/watch/${own[i % own.length].id}`); await p.waitForTimeout(60); } const want = own[5 % own.length].title; const v = await until(async () => { const x = await video(p); return x?.ms === want && x.t > 0.5 && !x.paused && x; }, 'video cuối phát'); ok(v.n === 1, `${v.n} thẻ video`); }, p);
  if (!on) return;
  const y = (await call('GET', '/youtube/popular')).items[0]; let f;
  const state = async () => { const e = embeds(p); return e.length === 1 ? ytState(e[0]) : null; };
  await check('PE', 'Từ video trong kho sang YouTube: video kho dừng, chỉ còn một nguồn', async () => { await go(p, `/youtube/${y.id}`); await until(async () => { const s = await state(); return s && s.t > 1 && !s.paused; }, 'YouTube phát', 40000); const v = await video(p); ok(!v || v.paused, 'video kho còn chạy'); [f] = embeds(p); await f.evaluate(() => { window.dau = 1; }); }, p);
  await check('MP', 'YouTube sang Mini Player rồi quay lại: cùng một khung, không tải lại', async () => {
    const a = await state(); for (const x of ['/', '/settings', '/library', '/queue']) { await go(p, x); await p.waitForTimeout(500); }
    const r = await p.evaluate(() => { const e = [...document.querySelectorAll('iframe')].concat([...document.querySelectorAll('*')].flatMap((x) => x.shadowRoot ? [...x.shadowRoot.querySelectorAll('iframe')] : [])).find((i) => i.getBoundingClientRect().width > 0)?.getBoundingClientRect(); return e && { w: e.width, h: e.height, right: innerWidth - e.right, bottom: innerHeight - e.bottom }; });
    ok(r && r.w >= 200 && r.h >= 200 && r.right < 40, JSON.stringify(r)); await shot(p, '23-mini-youtube');
    const b = await state(); ok(b && !b.paused && (b.t > a.t || b.ad), JSON.stringify([a, b])); ok(await f.evaluate(() => window.dau) === 1, 'khung đã tải lại');
    await go(p, `/youtube/${y.id}`); await p.waitForTimeout(700); const c = await state(); ok(c && c.id === b.id && !c.paused && await f.evaluate(() => window.dau) === 1, 'mất phiên khi quay lại'); return `khung ${r.w.toFixed(0)}x${r.h.toFixed(0)}, ${a.t.toFixed(1)} → ${c.t.toFixed(1)} s`;
  }, p);
  await check('SUB', 'Phụ đề YouTube tắt sẵn', async () => { [f] = embeds(p); const on = await f.evaluate(() => document.getElementById('movie_player').isSubtitlesOn?.()); ok(!on, 'YouTube tự bật phụ đề'); }, p);
  await check('SUB', 'Nút CC của YouTube vẫn bật được phụ đề', async () => { const has = await f.evaluate(() => { const b = document.querySelector('.ytp-subtitles-button, [aria-label*="hụ đề"]'); if (!b) return false; b.click(); return true; }); ok(has, 'không thấy nút CC'); await p.waitForTimeout(2500); ok(await f.evaluate(() => document.getElementById('movie_player').isSubtitlesOn?.()), 'bấm CC không có tác dụng'); }, p);
  await check('MP', 'Đóng Mini Player: YouTube dừng hẳn', async () => { await go(p, '/settings'); await p.waitForTimeout(500); await tap(p, 'Đóng trình phát'); await until(() => embeds(p).length === 0, 'gỡ khung'); }, p);
  await p.context().close();
}

async function queue() {
  const p = await open('hang-doi');
  const add = async (i, what) => { const c = p.getByRole('button', { name: 'Tùy chọn khác' }).nth(i); await tap(p, c); await menu(p, what); };
  await check('Q', 'Thêm vào hàng đợi, phát tiếp theo, rồi phát', async () => { await go(p, '/search?q=mo%20phong'); await p.getByRole('button', { name: 'Tùy chọn khác' }).nth(2).waitFor({ state: 'attached' }); await p.waitForTimeout(500); await add(0, 'Thêm vào hàng đợi'); await add(1, 'Thêm vào hàng đợi'); await add(2, 'Phát tiếp theo'); await go(p, '/queue'); await p.waitForTimeout(500); ok(await p.getByRole('button', { name: 'Bỏ khỏi hàng đợi' }).count() === 3, 'không đủ 3 mục'); await tap(p, /^Phát$/); await until(async () => (await video(p))?.t > 0.7, 'phát từ hàng đợi'); await shot(p, '24-hang-doi'); }, p);
  let kept;
  await check('Q', 'Hết bài thì sang bài sau trong hàng đợi, kể cả khi ở trang khác', async () => { const a = (await video(p)).ms; await go(p, '/settings'); await p.evaluate(() => { const v = document.querySelector('video'); v.currentTime = v.duration - 1; }); kept = await until(async () => { const v = await video(p); return v && v.ms !== a && v.t > 0.5 && !v.paused && v.ms; }, 'bài hai'); ok(p.url().includes('/settings'), 'bị đổi trang'); }, p);
  await check('Q', 'Tải lại trang: hàng đợi, bài và vị trí còn nguyên', async () => { await p.evaluate(() => { document.querySelector('video').currentTime = 12; }); await p.waitForTimeout(12000); const t = (await video(p)).t; await go(p, '/queue'); await p.reload(); await a11y(p); await p.waitForTimeout(800); ok(await p.getByRole('button', { name: 'Bỏ khỏi hàng đợi' }).count() === 3, 'mất mục'); await tap(p, /Phát tiếp từ/); const v = await until(async () => { const x = await video(p); return x?.ms === kept && x.t > 8 && x; }, 'đúng bài, đúng chỗ'); return `${t.toFixed(0)} s → ${v.t.toFixed(0)} s`; }, p);
  await p.context().close();
}

async function localFiles() {
  const dir = mkdtempSync(join(tmpdir(), 'tuber-local-')), src = ['-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=24', '-f', 'lavfi', '-i', 'sine=440', '-t', '4'], v = ['-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:a', 'aac'], snd = ['-map', '1:a'];
  const kinds = { mp4: v, mov: v, mkv: v, webm: ['-c:v', 'libvpx', '-c:a', 'libopus'], mp3: snd, aac: snd, m4a: snd, wav: snd, flac: snd };
  await Promise.all(Object.entries(kinds).map(([k, a]) => run('ffmpeg', ['-v', 'error', ...src, ...a, join(dir, `thu-${k}.${k}`)])));
  writeFileSync(join(dir, 'hong.mp4'), 'không phải video');
  const p = await open('file-may', {}, '#/local'), sent = []; p.on('request', (r) => { if (r.url().startsWith(API) && r.method() !== 'GET' && r.method() !== 'OPTIONS') sent.push(`${r.method()} ${r.url()} ${r.postData() ?? ''}`); });
  const good = [];
  await check('LM', 'Chọn nhiều file; file hỏng bị từ chối, không sập', async () => { const c = p.waitForEvent('filechooser'); await tap(p, 'Chọn file'); await (await c).setFiles([...Object.keys(kinds).map((k) => join(dir, `thu-${k}.${k}`)), join(dir, 'hong.mp4')]); await p.getByText(/Đã thêm/).first().waitFor({ state: 'attached', timeout: 30000 }); const s = await p.getByText(/Đã thêm/).first().textContent(); ok(!await p.getByRole('button', { name: /^hong/ }).count(), 'file hỏng lọt vào'); await p.waitForTimeout(500); await shot(p, '25-file-tren-may'); return s; }, p);
  await check('LM', 'Phát thử từng định dạng', async () => { for (const k of Object.keys(kinds)) { await go(p, '/local'); await p.waitForTimeout(350); const b = p.getByRole('button', { name: new RegExp(`(^|\\s)thu-${k}(\\s|$)`) }).first(); if (!await b.count()) continue; for (let i = 0; i < 10; i++) { const r = await b.boundingBox(); if (r && r.y > 80 && r.y + r.height < 700) break; await p.mouse.move(700, 450); await p.mouse.wheel(0, r && r.y < 80 ? -200 : 200); await p.waitForTimeout(450); } await p.waitForTimeout(300); await tap(p, b); await until(async () => { const m = await p.evaluate(() => [navigator.mediaSession.metadata?.title, navigator.mediaSession.playbackState]); return m[0] === `thu-${k}` && m[1] === 'playing'; }, `phát ${k}`, 8000); await says(p, /^0:0[1-4]$/); good.push(k); } /* nhạc không có hình nên thẻ video không nằm trong trang: xem đồng hồ trên giao diện */ ok(good.length >= 6, good.join()); await shot(p, '26-dang-phat-nhac'); return `phát được: ${good.join(', ')}; không được: ${Object.keys(kinds).filter((k) => !good.includes(k)).join(', ') || 'không có'}`; }, p);
  await check('LM', 'Không gửi gì về file lên máy chủ', async () => ok(!sent.some((x) => /thu-|local/.test(x)), sent.join().slice(0, 200)), p);
  await check('LM', 'Tải lại trang: danh sách còn, báo cần chọn lại, không sập', async () => { await go(p, '/local'); await p.reload(); await a11y(p); await says(p, /Cần chọn lại file/); }, p);
  await p.context().close(); rmSync(dir, { recursive: true, force: true });
}

async function sync() {
  const u = await account('Đồng Bộ'), p = await open('dong-bo'); await login(p, u); const v = own[1], n = `Danh sách ${Date.now()}`;
  await check('SY', 'Mất mạng: thích và tạo playlist vẫn được, giữ trên máy', async () => { await go(p, `/watch/${v.id}`); await btn(p, /Yêu thích$/).waitFor({ state: 'attached' }); await until(async () => (await video(p))?.t > 0.5, 'phát'); await p.context().setOffline(true); await tap(p, p.getByRole('button', { name: 'Yêu thích', exact: true })); await tap(p, p.getByRole('button', { name: 'Hàng đợi', exact: true }).last()); await go(p, '/me'); await says(p, /thay đổi chờ có mạng|Đang đồng bộ/); await shot(p, '27-cho-dong-bo'); ok(!(await call('GET', `/videos/${v.id}`, null, u.token)).liked, 'máy chủ đã nhận?'); }, p);
  await check('SY', 'Có mạng lại: tự gửi, máy chủ nhận đúng một lần', async () => { await p.context().setOffline(false); await until(async () => (await call('GET', '/me/likes', null, u.token)).items.filter((x) => x.id === v.id).length === 1, 'máy chủ có lượt thích', 40000, 1500); await says(p, /^Đã đồng bộ/); }, p);
  await check('SY', 'Hai thiết bị cùng sửa một playlist: không mất video của bên nào', async () => {
    const pl = await call('POST', '/playlists', { title: n }, u.token), add = (dev, id) => call('POST', '/me/sync', { deviceId: dev.padEnd(12, 'x'), sentAt: new Date().toISOString(), ops: [{ op: crypto.randomUUID(), type: 'playlist.add', at: new Date().toISOString(), playlist: pl.id, source: 'tuber', id }] }, u.token);
    await Promise.all([add('may-a', own[0].id), add('may-b', own[1].id)]); const got = (await call('GET', `/playlists/${pl.id}`, null, u.token)).items.map((x) => x.id); ok(got.length === 2, `${got.length} video`);
    await go(p, `/playlist/${pl.id}`); await p.getByText(n).first().waitFor({ state: 'attached' }); await p.waitForTimeout(700); await shot(p, '28-playlist'); ok(await p.getByRole('button', { name: 'Bỏ khỏi playlist' }).count() === 2, 'giao diện thiếu video');
  }, p);
  await check('AU', 'Token truy cập hết hạn: làm mới một lần, trang vẫn chạy', async () => { let hit = 0, fresh = 0; await p.route(`${API}/me/likes**`, async (r) => { if (r.request().method() === 'GET' && hit++ === 0) return r.fulfill({ status: 401, headers: { 'access-control-allow-origin': WEB, 'access-control-allow-credentials': 'true' }, contentType: 'application/json', body: '{"message":"hết hạn"}' }); return r.continue(); }); p.on('request', (r) => { if (r.url().endsWith('/auth/refresh') && r.method() === 'POST') fresh++; }); await go(p, '/likes'); await p.getByRole('button', { name: 'Bỏ yêu thích' }).first().waitFor({ state: 'attached' }); ok(fresh === 1, `làm mới ${fresh} lần`); }, p);
  await check('AU', 'Phiên bị thu hồi: báo đăng nhập lại, giữ thay đổi, đăng nhập xong thì gửi', async () => {
    for (const s of (await call('GET', '/me/sessions', null, u.token)).items) await call('DELETE', `/me/sessions/${s.id}`, null, u.token);
    await p.reload(); await a11y(p); await btn(p, 'Đăng nhập lại').waitFor({ state: 'attached' }); await shot(p, '29-het-phien'); await tap(p, 'Đăng nhập lại'); await fill(p, 'Email', u.email); await fill(p, 'Mật khẩu', u.password); await p.keyboard.press('Enter'); await until(async () => !p.url().includes('/login'), 'đăng nhập lại'); await go(p, '/likes'); await p.getByRole('button', { name: 'Bỏ yêu thích' }).first().waitFor({ state: 'attached' });
  }, p);
  await p.context().close();
}
await Promise.all(Object.entries({ engine, queue, localFiles, sync }).filter(([k]) => !only || only.includes(k)).map(([k, f]) => f().catch((e) => check('??', k, () => { throw e; }))));
const v = browser.version(); await browser.close();
const n = results.filter((r) => r.ok).length;
if (!only) writeFileSync(new URL('../evidence/web-platform.txt', import.meta.url), `Edge ${v} (headless)\n` + results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.t} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
