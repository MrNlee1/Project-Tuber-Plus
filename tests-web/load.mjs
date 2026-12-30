// Đo dung lượng và thời gian tải trang chủ web, bộ nhớ đệm trống. Lấy trung vị 5 lần.
import { chromium } from 'playwright-core';
const b = await chromium.launch({ channel: 'msedge', headless: true }), rows = [];
for (let i = 0; i < 5; i++) {
  const c = await b.newContext({ viewport: { width: 1366, height: 768 } }), p = await c.newPage(), cdp = await c.newCDPSession(p);
  let bytes = 0, n = 0; await cdp.send('Network.enable'); cdp.on('Network.loadingFinished', (e) => { bytes += e.encodedDataLength; n++; });
  const s = performance.now(); let feed = 0; p.on('response', (r) => { if (/\/feed/.test(r.url())) feed ||= performance.now() - s; });
  await p.goto('http://localhost:5173/'); await p.locator('flt-semantics-placeholder').waitFor({ state: 'attached' });
  while (!feed && performance.now() - s < 20000) await p.waitForTimeout(50);
  if (!feed) throw new Error('không thấy yêu cầu /feed');
  await p.waitForLoadState('networkidle'); rows.push({ feed, bytes, n }); await c.close();
}
await b.close();
const m = (k) => rows.map((r) => r[k]).sort((a, z) => a - z)[2];
console.log(`Web, máy chủ cục bộ, đệm trống: giao diện chạy và có dữ liệu sau ${m('feed').toFixed(0)} ms; ${(m('bytes') / 1048576).toFixed(2)} MB qua mạng; ${m('n')} yêu cầu`);
