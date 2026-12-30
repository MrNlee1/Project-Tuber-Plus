// Mô phỏng sự cố: mất mạng khi đang phát, file gốc bị xóa, bộ nhớ trình duyệt đầy.
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { account, API, browser, call, check, errors, login, ok, open, results, says, shot, tap, until, video } from './lib.mjs';
const own = (await call('GET', '/feed?limit=20&kind=video')).items, long = [...own].sort((a, b) => b.durationS - a.durationS)[0], other = own.find((v) => v.id !== long.id);
const go = (p, x) => p.evaluate((h) => { location.hash = h; }, x), plays = (p, from = 0.3) => until(async () => { const v = await video(p); return v && !v.paused && v.t > from && v; }, `phát quá giây ${from}`, 15000);
async function network() {
  const p = await open('mat-mang'); let cut = false; await p.route((u) => u.href.startsWith(API), (r) => (cut && /\.(m4s|ts|mp4|m3u8)(\?|$)/.test(r.request().url()) ? r.abort('internetdisconnected') : r.continue()));
  let at = 0;
  await check('T12', 'Mất mạng khi đang phát: báo lỗi rõ ràng, không đứng im', async () => {
    cut = false; await p.route((u) => /\.(m4s|ts)(\?|$)/.test(u.pathname), async (r) => { if (cut) return r.abort('internetdisconnected'); await new Promise((d) => setTimeout(d, 700)); return r.continue(); });
    await go(p, `/watch/${long.id}`); await plays(p, 0.8); cut = true; at = (await video(p)).t;
    await says(p, /Mất kết nối tới video/, 60000); await shot(p, '36-mat-mang'); return `${long.durationS} s, cắt mạng ở giây ${at.toFixed(1)}`;
  }, p);
  await check('T12', 'Có mạng lại, bấm Thử lại: phát tiếp từ chỗ dở', async () => { const s = (await video(p))?.t ?? 0; cut = false; await tap(p, 'Thử lại'); await until(async () => { const v = await video(p); return v && !v.paused && v.t > 0.3; }, 'phát lại'); const v = await video(p); ok(v.t > s - 3, `đứng ở ${s.toFixed(1)} s nhưng phát lại từ ${v.t.toFixed(1)} s`); return `${s.toFixed(1)} → ${v.t.toFixed(1)} s`; }, p);
  await check('T12', 'Mất hẳn mạng rồi mở video khác: có thông báo và nút Thử lại, có mạng thì chạy', async () => { await go(p, '/'); await p.waitForTimeout(500); await p.context().setOffline(true); await go(p, `/watch/${other.id}`); const b = p.getByRole('button', { name: 'Thử lại' }).first(); await b.waitFor({ state: 'attached' }); await p.context().setOffline(false); await tap(p, b); await plays(p); }, p);
  await p.context().close();
}
async function removed() {
  const dir = mkdtempSync(join(tmpdir(), 'tuber-xoa-')), f = join(dir, 'se-xoa.mp4'); execFileSync('ffmpeg', ['-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=24', '-t', '4', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', f]);
  const p = await open('xoa-file', {}, '#/local');
  await check('T10', 'File gốc bị xóa: báo rõ, không sập, video khác vẫn phát', async () => { const c = p.waitForEvent('filechooser'); await tap(p, 'Chọn file'); await (await c).setFiles(f); await says(p, /Đã thêm/, 20000); rmSync(f); await p.waitForTimeout(500); await tap(p, p.getByRole('button', { name: /se-xoa/ }).first()); const m = await says(p, /Không đọc được file/, 15000); await shot(p, '37-file-bi-xoa'); await go(p, `/watch/${own[0].id}`); await plays(p); return `"${m}"`; }, p);
  await p.context().close(); rmSync(dir, { recursive: true, force: true });
}
async function full() {
  const p = await open('day-bo-nho'), u = await account();
  await check('T14', 'Bộ nhớ trình duyệt đầy: vẫn phát và lưu được lên máy chủ', async () => {
    await login(p, u); const left = await p.evaluate(() => { let n = 1 << 20, i = 0; while (n >= 1) { try { localStorage.setItem('zz' + i++, 'x'.repeat(n)); } catch { n >>= 1; } } try { localStorage.setItem('zzz', 'xx'); return 'còn'; } catch { return 'đầy'; } }); ok(left === 'đầy', 'chưa làm đầy được');
    const n = errors.length; await go(p, `/watch/${own[0].id}`); await plays(p); await tap(p, p.getByRole('button', { name: /^(Thích|\d+ lượt thích|Yêu thích)/ }).first()); await until(async () => (await call('GET', '/me/likes', undefined, u.token)).items.length === 1, 'máy chủ nhận lượt thích', 10000); await says(p, /Bộ nhớ của ứng dụng đã đầy/).catch(() => { throw new Error('không báo bộ nhớ đầy'); }); await go(p, '/queue'); await p.waitForTimeout(600); await go(p, `/watch/${other.id}`); await plays(p); await shot(p, '38-day-bo-nho'); return `${errors.length - n} lỗi trong console`;
  }, p); await p.context().close();
}
await Promise.all([network(), removed(), full()]); await browser.close();
const n = results.filter((r) => r.ok).length; writeFileSync(new URL('../evidence/web-faults.txt', import.meta.url), results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.t} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length}\n`); console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
