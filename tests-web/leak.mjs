// Rò rỉ bộ nhớ và phiên sót: mở, đóng, đổi nguồn nhiều vòng rồi đo sau khi dọn rác.
import { writeFileSync } from 'node:fs';
import { browser, call, check, ok, open, results, tap, until, video } from './lib.mjs';
const own = (await call('GET', '/feed?limit=20&kind=video')).items, on = (await call('GET', '/youtube/status')).enabled, yt = on ? (await call('GET', '/youtube/popular')).items : [];
const p = await open('ro-ri'), cdp = await p.context().newCDPSession(p), go = (x) => p.evaluate((h) => { location.hash = h; }, x);
const measure = async () => { for (let i = 0; i < 3; i++) { await cdp.send('HeapProfiler.collectGarbage'); await p.waitForTimeout(200); } const m = Object.fromEntries((await cdp.send('Performance.getMetrics')).metrics.map((x) => [x.name, x.value])); return { mb: m.JSHeapUsedSize / 1048576, nodes: m.Nodes, listeners: m.JSEventListeners, embeds: p.frames().filter((f) => /\/embed\//.test(f.url())).length, videos: await p.evaluate(() => document.querySelectorAll('video').length) }; };
await cdp.send('Performance.enable');
const lap = async (i) => { await go(`/watch/${own[i % own.length].id}`); await until(async () => (await video(p))?.t > 0.2, 'phát'); await go('/settings'); await p.waitForTimeout(150); if (yt.length && i % 3 === 0) { await go(`/youtube/${yt[i % 4].id}`); await until(() => p.frames().some((f) => /\/embed\//.test(f.url())), 'khung'); await p.waitForTimeout(500); await go('/settings'); await p.waitForTimeout(200); } await tap(p, 'Đóng trình phát'); await p.waitForTimeout(150); };
await check('LEAK', '18 vòng mở, thu nhỏ, đổi nguồn, đóng: không còn phiên sót, bộ nhớ không tăng đều', async () => {
  for (let i = 0; i < 6; i++) await lap(i); const a = await measure(); for (let i = 6; i < 12; i++) await lap(i); const b = await measure(); for (let i = 12; i < 18; i++) await lap(i); const c = await measure();
  ok(c.embeds === 0 && c.videos === 0, JSON.stringify(c)); const s = [a, b, c].map((x) => `${x.mb.toFixed(1)} MB, ${x.nodes} nút, ${x.listeners} listener`).join(' → ');
  ok(c.mb - a.mb < 8 && c.nodes < a.nodes * 1.5 + 200 && c.listeners < a.listeners * 1.5 + 50, s); return s;
}, p);
await browser.close(); writeFileSync(new URL('../evidence/web-leak.txt', import.meta.url), results.map((r) => `${r.ok ? 'ĐẠT ' : 'LỖI '} ${r.name} — ${r.note}`).join('\n') + '\n'); process.exit(results.every((r) => r.ok) ? 0 : 1);
