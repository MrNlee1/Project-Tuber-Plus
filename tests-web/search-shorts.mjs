// Tìm video ngắn thật trên YouTube: mọi kết quả phải nằm trong danh sách Shorts chính thức của kênh. Tốn 1 lượt tìm.
import { writeFileSync } from 'node:fs';
import { browser, call, check, ok, open, results, shot, tap, until, WEB, ytState } from './lib.mjs';
const q = 'nấu ăn', d = await call('GET', `/youtube/search?q=${encodeURIComponent(q)}&kind=short&sort=relevance`), p = await open('tim-ngan', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });
await check('SS', 'Kết quả chỉ gồm video ngắn đã xác nhận', async () => { ok(d.items.length > 0, 'không có kết quả'); ok(d.items.every((v) => v.kind === 'short' && v.durationS <= 180), 'lẫn video dài'); return `${d.items.length} video, ${d.unverified ?? 0} chưa xác định nên không hiện`; });
await check('SS', 'Mở kết quả: ở lại trang Video ngắn, vuốt trong đúng kết quả tìm', async () => {
  await p.goto(`${WEB}/#/shorts/search?q=${encodeURIComponent(q)}`); const c = p.getByRole('button', { name: d.items[0].title.slice(0, 14) }).first(); await c.waitFor({ state: 'attached' }); await p.waitForTimeout(1200); await shot(p, '30-tim-video-ngan'); for (let i = 0; i < 12; i++) { const b = await c.boundingBox(); if (b && b.y + b.height / 2 < 700) break; await p.mouse.move(195, 500); await p.mouse.wheel(0, 200); await p.waitForTimeout(300); } await tap(p, c);
  const cur = () => p.frames().filter((f) => /\/embed\//.test(f.url())), id = (not) => until(async () => { const f = cur(); if (f.length !== 1) return; const s = await ytState(f[0]); return s?.t > 0.5 && s.id !== not && s.id; }, 'phát', 30000);
  const a = await id(); await tap(p, 'Video tiếp theo'); const b = await id(a), ids = d.items.map((v) => v.id); ok(ids.includes(a) && ids.includes(b), `${a} ${b} ngoài kết quả`); ok(p.url().includes('/shorts'), p.url()); await shot(p, '31-video-ngan-tu-tim'); return `${a} → ${b}`;
}, p);
for (const [n, h] of [['32-mobile-trang-chu', '/'], ['33-mobile-ca-nhan', '/me'], ['34-mobile-tim', '/search'], ['35-mobile-nhac', '/music']]) { await p.goto(`${WEB}/#${h}`); await p.waitForTimeout(2200); await shot(p, n); }
await browser.close(); writeFileSync(new URL('../evidence/web-search-shorts.txt', import.meta.url), results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name}${r.note ? ` — ${r.note}` : ''}`).join('\n') + '\n'); process.exit(results.every((r) => r.ok) ? 0 : 1);
