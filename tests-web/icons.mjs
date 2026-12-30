// Vẽ biểu tượng ứng dụng từ cùng hình khối với logo trong app/lib/brand.dart rồi ghi đè icon của mọi nền tảng.
import { chromium } from 'playwright-core';
import { readdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const app = fileURLToPath(new URL('../app/', import.meta.url));
const b = await chromium.launch({ channel: process.env.CHANNEL ?? 'msedge' }), p = await b.newPage();
// pad: lề quanh logo; bg: nền; round: bo góc nền
async function png(px, { pad = .18, bg = '#0E1012', round = 0 } = {}) {
  await p.setViewportSize({ width: px, height: px });
  const s = 100 * (1 - 2 * pad), o = 100 * pad;
  await p.setContent(`<style>*{margin:0}svg{display:block;width:${px}px;height:${px}px}</style><svg viewBox="0 0 100 100">${bg ? `<rect width="100" height="100" rx="${round}" fill="${bg}"/>` : ''}<g transform="translate(${o} ${o}) scale(${s / 100})"><g fill="#19C6B0"><rect x="20" width="60" height="100" rx="16"/><rect y="20" width="100" height="60" rx="16"/></g><path d="M38 28L74 50L38 72Z" fill="${bg ?? '#0E1012'}"/></g></svg>`);
  return p.screenshot({ omitBackground: true, clip: { x: 0, y: 0, width: px, height: px } });
}
const put = async (f, px, o) => writeFileSync(app + f, await png(px, o));
await put('web/favicon.png', 32, { pad: .06, round: 20 });
for (const s of [192, 512]) { await put(`web/icons/Icon-${s}.png`, s, { round: 22 }); await put(`web/icons/Icon-maskable-${s}.png`, s, { pad: .24 }); }
for (const [d, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) await put(`android/app/src/main/res/mipmap-${d}/ic_launcher.png`, s, { round: 22 });
const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset/';
for (const f of readdirSync(app + ios)) { const m = f.match(/-([\d.]+)x[\d.]+@(\d)x\.png$/); if (m) await put(ios + f, Math.round(m[1] * m[2])); }
const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset/';
for (const f of readdirSync(app + mac)) { const m = f.match(/_(\d+)\.png$/); if (m) await put(mac + f, +m[1], { round: 22 }); }
// ICO chứa PNG
const sizes = [16, 24, 32, 48, 64, 256], imgs = []; for (const s of sizes) imgs.push(await png(s, { pad: s < 48 ? .06 : .16, round: 20 }));
const head = Buffer.alloc(6 + 16 * sizes.length); head.writeUInt16LE(1, 2); head.writeUInt16LE(sizes.length, 4);
let off = head.length; sizes.forEach((s, i) => { const o = 6 + 16 * i; head[o] = head[o + 1] = s & 255; head.writeUInt16LE(1, o + 4); head.writeUInt16LE(32, o + 6); head.writeUInt32LE(imgs[i].length, o + 8); head.writeUInt32LE(off, o + 12); off += imgs[i].length; });
writeFileSync(app + 'windows/runner/resources/app_icon.ico', Buffer.concat([head, ...imgs]));
await b.close(); console.log('Đã ghi icon');
