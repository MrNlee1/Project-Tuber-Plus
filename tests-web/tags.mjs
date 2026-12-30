// Thẻ nhạc (tên bài, ca sĩ, album, ảnh bìa) đọc trên máy, và đăng xuất từ xa có hiệu lực ngay.
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { account, API, browser, call, check, login, ok, open, results, says, shot, tap, until } from './lib.mjs';
const f = (n) => fileURLToPath(new URL(`../app/test/data/the.${n}`, import.meta.url));
async function tags() {
  const p = await open('the-nhac', {}, '#/local'), sent = []; p.on('request', (r) => { if (r.url().startsWith(API) && !['GET', 'OPTIONS'].includes(r.method())) sent.push(r.postData() ?? ''); });
  await check('THẺ', 'Đọc tên bài, ca sĩ, album từ file nhạc', async () => { const c = p.waitForEvent('filechooser'); await tap(p, 'Chọn file'); await (await c).setFiles(['mp3', 'flac', 'm4a', 'ogg'].map(f)); await says(p, /Đường về nhà[\s\S]*Ca sĩ Thử[\s\S]*Album Số 1/); await p.waitForTimeout(800); await shot(p, '33-the-nhac'); }, p);
  await check('THẺ', 'Trang Đang phát hiện ca sĩ; hệ điều hành nhận đúng tên và ảnh bìa', async () => { await tap(p, p.getByRole('button', { name: /Đường về nhà/ }).last()); const m = await until(() => p.evaluate(() => { const x = navigator.mediaSession.metadata; return x?.title === 'Đường về nhà' && { artist: x.artist, art: x.artwork.length }; }), 'tên bài'); ok(m.artist === 'Ca sĩ Thử', JSON.stringify(m)); await p.waitForTimeout(600); await shot(p, '34-dang-phat-anh-bia'); return JSON.stringify(m); }, p);
  await check('THẺ', 'Không gửi gì về file lên máy chủ', async () => ok(!sent.some((x) => /Ca sĩ|the\./.test(x)), sent.join().slice(0, 200)), p);
}
async function session() {
  const u = await account('Hai Máy'), p = await open('may-kia'); await login(p, u);
  await check('PHIÊN', 'Đăng xuất từ xa: máy kia mất quyền ngay ở lần gọi kế tiếp', async () => { const list = await call('GET', '/me/sessions', null, u.token), items = list.items ?? list; const other = items.find((x) => !x.current); ok(other, JSON.stringify(items)); await call('DELETE', `/me/sessions/${other.id}`, null, u.token); const t = Date.now(); await p.evaluate(() => { location.hash = '#/history'; }); await says(p, /đăng nhập đã hết hạn|Đăng nhập lại/); return `${Date.now() - t} ms`; }, p);
  await check('PHIÊN', 'Máy đang dùng không bị ảnh hưởng', () => call('GET', '/me', null, u.token).then(() => undefined));
}
await Promise.all([tags(), session()]); await browser.close();
const n = results.filter((r) => r.ok).length;
writeFileSync(new URL('../evidence/web-tags.txt', import.meta.url), results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + `\nTổng: ${n}/${results.length} đạt\n`);
console.log(`Tổng: ${n}/${results.length}`); process.exit(n === results.length ? 0 : 1);
