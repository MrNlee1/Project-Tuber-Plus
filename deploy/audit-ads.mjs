// Quét phụ thuộc đã khóa phiên bản, manifest và file build để tìm SDK/tên miền quảng cáo hoặc đo lường.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
const pkg = /(^|[\/_.@-])(admob|google_mobile_ads|applovin|unity_ads|ironsource|vungle|mopub|adcolony|chartboost|inmobi|startapp|tapjoy|appsflyer|adjust_sdk|branch_sdk|firebase_analytics|facebook_app_events|mixpanel|amplitude|segment|google_analytics|prebid|adsense)/i;
const hosts = /(doubleclick\.net|googlesyndication|googleadservices|google-analytics\.com|googletagmanager|admob|applovin\.com|unityads|adnxs\.com|scorecardresearch|connect\.facebook\.net|app-measurement\.com)/gi;
let bad = 0;
const fail = (m) => { bad++; console.log('PHÁT HIỆN', m); };
const lock = JSON.parse(readFileSync(join(root, 'backend/package-lock.json'), 'utf8'));
const npm = Object.keys(lock.packages).filter(Boolean).map((p) => p.split('node_modules/').pop());
const dart = [...readFileSync(join(root, 'app/pubspec.lock'), 'utf8').matchAll(/^  ([a-z0-9_]+):$/gm)].map((m) => m[1]);
npm.filter((n) => pkg.test(n)).forEach((n) => fail(`npm ${n}`)); dart.filter((n) => pkg.test(n)).forEach((n) => fail(`pub ${n}`));
const walk = (d) => !existsSync(d) ? [] : readdirSync(d).flatMap((f) => { const p = join(d, f); return statSync(p).isDirectory() ? (/node_modules|\.data$|\.dart_tool|\.gradle/.test(p) ? [] : walk(p)) : [p]; });
const src = ['backend/src', 'app/lib', 'app/web', 'app/android/app/src', 'app/ios/Runner', 'app/build/web'].flatMap((d) => walk(join(root, d))).filter((f) => /\.(ts|dart|js|mjs|json|xml|plist|html|kt)$/.test(f));
for (const f of src) { const m = new Set(readFileSync(f, 'utf8').match(hosts) ?? []); if (m.size) fail(`${f.slice(root.length)}: ${[...m].join(', ')}`); }
if (/com\.google\.android\.gms\.permission\.AD_ID/.test(walk(join(root, 'app/android/app/src')).filter((f) => f.endsWith('.xml')).map((f) => readFileSync(f, 'utf8')).join())) fail('quyền AD_ID');
console.log(`npm: ${npm.length} gói · pub: ${dart.length} gói · file mã/build: ${src.length} · phát hiện: ${bad}`);
process.exit(bad ? 1 : 0);
