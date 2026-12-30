// Chia sẻ TuBer Plus đang chạy trên máy này cho người thân qua một link https, dùng được trên điện thoại.
//   node deploy/chia-se.mjs                 mở bằng Tailscale Funnel: địa chỉ cố định, miễn phí, cần cài Tailscale và đăng nhập
//   node deploy/chia-se.mjs --cloudflare    mở bằng đường hầm tạm của Cloudflare (đường dẫn cloudflared.exe ở biến CLOUDFLARED)
//   node deploy/chia-se.mjs --thu           chỉ chạy tại http://localhost:5181 để kiểm thử
// Dùng được theo hai cách, đều cần mã trong link: mở thẳng địa chỉ này (/ là web, /api là máy chủ), hoặc web đặt ở nơi khác
// như Netlify rồi gọi về /api kèm mã ở header x-ma. Tắt chương trình là link ngừng.
import { execFileSync, spawn } from 'node:child_process';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { createReadStream, existsSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { Resolver } from 'node:dns/promises';
import { createServer, request } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createGzip } from 'node:zlib';
const at = (p) => fileURLToPath(new URL(p, import.meta.url)), thu = process.argv.includes('--thu'), backend = at('../backend');
// Bản thử dùng cổng riêng, và chọn được thư mục web (WEB_DIR), để không đụng tới link đang chia sẻ.
const web = thu && process.env.WEB_DIR ? normalize(process.env.WEB_DIR) : at('../app/build/web-share'), PORT = thu ? 5181 : 5180, API = thu ? 8082 : 8081, cf = process.argv.includes('--cloudflare');
if (!existsSync(join(web, 'index.html'))) throw new Error('Chưa có bản web chia sẻ. Chạy deploy/build-chia-se.ps1 trước.');
const kids = [];
const stop = (c = 0) => { for (const k of kids) k.kill(); process.exit(c); };
process.on('SIGINT', () => stop()); process.on('SIGTERM', () => stop());

// Mã vào cửa: giữ nguyên giữa các lần chạy; xóa file này để đổi mã và chặn link cũ.
const codeFile = join(backend, '.data', 'ma-chia-se.txt');
if (!existsSync(codeFile)) writeFileSync(codeFile, randomBytes(9).toString('base64url'));
const code = readFileSync(codeFile, 'utf8').trim(), hash = (s) => createHash('sha256').update(s).digest(), pass = hash(`ve:${code}`).toString('hex');
const same = (a, b) => timingSafeEqual(hash(a), hash(b));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.ico': 'image/x-icon', '.ttf': 'font/ttf', '.otf': 'font/otf', '.css': 'text/css' };

const enter = `ve=${pass}; Path=/; Max-Age=2592000; HttpOnly; SameSite=Lax${thu ? '' : '; Secure'}`, apk = join(backend, '.data', 'TuBer-Plus.apk');
createServer((q, r) => {
  // Cổng chỉ nghe ở máy này, nên địa chỉ người xem do chính đường hầm ghi.
  const ip = String((cf ? q.headers['cf-connecting-ip'] : String(q.headers['x-forwarded-for'] ?? '').split(',').at(-1).trim()) || q.socket.remoteAddress), u = new URL(q.url, 'http://x');
  r.setHeader('x-robots-tag', 'noindex, nofollow'); r.setHeader('x-content-type-options', 'nosniff'); r.setHeader('referrer-policy', 'strict-origin-when-cross-origin');
  const isApi = u.pathname === '/api' || u.pathname.startsWith('/api/');
  // Web ở địa chỉ khác được gọi, nhưng phải tự gửi mã; trình duyệt không gửi cookie kèm khi nguồn là *.
  const cors = { 'access-control-allow-origin': '*', 'access-control-expose-headers': 'content-length, content-range, retry-after', 'cross-origin-resource-policy': 'cross-origin' };
  if (isApi && q.method === 'OPTIONS') { r.writeHead(204, { ...cors, 'access-control-allow-methods': 'GET, HEAD, POST, PUT, PATCH, DELETE', 'access-control-allow-headers': 'authorization, content-type, range, x-ma', 'access-control-max-age': '86400' }); return r.end(); }
  const ma = u.searchParams.get('ma'), cookie = /(?:^|; )ve=([0-9a-f]{64})/.exec(q.headers.cookie ?? '')?.[1], sent = q.headers['x-ma'];
  const media = (u.pathname.startsWith('/api/media/') || /^\/api\/free-music\/[\w.-]+\/cover$/.test(u.pathname)) && /^(GET|HEAD)$/.test(q.method); // địa chỉ video, ảnh đã có chữ ký riêng do máy chủ kiểm
  // Điện thoại mở app từ màn hình chính bằng địa chỉ trong manifest: iPhone không mang cookie của Safari sang, nên địa chỉ đó kèm mã. Chỉ người đã qua cửa mới nhận được.
  const right = ma && same(ma, code), inside = right || cookie && same(cookie, pass);
  if (u.pathname === '/manifest.json') {
    const m = JSON.parse(readFileSync(join(web, 'manifest.json'), 'utf8')); if (inside) m.start_url = `/?ma=${code}`;
    r.writeHead(200, { 'content-type': 'application/manifest+json; charset=utf-8', 'cache-control': 'private, no-store' }); return r.end(JSON.stringify(m));
  }
  const icon = /^\/(favicon\.png|icons\/[\w-]+\.png)$/.test(u.pathname); // hệ điều hành tự tải biểu tượng, không gửi cookie
  // Địa chỉ luôn giữ mã: mở từ Zalo rồi chuyển sang Safari, chép lại địa chỉ, hay thêm vào màn hình chính đều không mất mã.
  if (inside && (u.pathname === '/' || u.pathname === '/index.html') && /^(GET|HEAD)$/.test(q.method)) {
    r.setHeader('set-cookie', enter); r.setHeader('cache-control', 'private, no-store');
    if (!right) { r.writeHead(302, { location: `/?ma=${code}` }); return r.end(); }
    r.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    return r.end(readFileSync(join(web, 'index.html'), 'utf8').replace('href="manifest.json"', `href="manifest.json?ma=${code}"`));
  }
  if (!inside && !icon && !(isApi && (media || sent && same(String(sent), code)))) {
    if (isApi) { r.writeHead(403, { ...cors, 'content-type': 'application/json; charset=utf-8' }); return r.end(JSON.stringify({ message: 'Hãy mở đúng link đầy đủ mà bạn nhận được' })); }
    r.writeHead(403, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' });
    return r.end(`<!DOCTYPE html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>TuBer Plus</title><body style="font:17px/1.5 sans-serif;padding:32px 24px;max-width:420px;margin:auto;background:#0e1012;color:#fff"><h1 style="font-size:22px">${ma ? 'Mã chưa đúng' : 'Nhập mã để vào'}</h1><p>Mở đúng link đầy đủ mà bạn nhận được, hoặc nhập phần mã đứng sau chữ <b>ma=</b> trong link.</p><form action="/"><input name="ma" aria-label="Mã" required autocapitalize="none" autocorrect="off" autocomplete="off" spellcheck="false" style="font-size:18px;padding:12px;width:100%;box-sizing:border-box;border-radius:8px;border:1px solid #566168;background:#171a1d;color:#fff"><button style="margin-top:14px;font-size:17px;padding:12px 28px;border:0;border-radius:24px;background:#19c6b0;color:#00201c;font-weight:700">Vào</button></form></html>`);
  }
  if (isApi) {
    const headers = { ...q.headers, host: `127.0.0.1:${API}`, 'x-forwarded-for': ip }; for (const h of ['cookie', 'origin', 'x-ma']) delete headers[h];
    const x = request({ host: '127.0.0.1', port: API, method: q.method, path: q.url.slice(4) || '/', headers }, (a) => { r.writeHead(a.statusCode, { ...a.headers, ...cors }); a.pipe(r); });
    x.on('error', () => { if (!r.headersSent) r.writeHead(502, cors); r.end(); });
    r.on('close', () => x.destroy());
    return q.pipe(x);
  }
  if (u.pathname === '/TuBer-Plus.apk' && existsSync(apk)) { // bản Android có sẵn mã, nên chỉ người đã qua cửa tải được
    r.writeHead(200, { 'content-type': 'application/vnd.android.package-archive', 'content-length': statSync(apk).size, 'content-disposition': 'attachment; filename="TuBer-Plus.apk"' });
    return q.method === 'HEAD' ? r.end() : createReadStream(apk).pipe(r);
  }
  let f; try { f = normalize(join(web, decodeURIComponent(u.pathname))); } catch { r.writeHead(400); return r.end(); }
  if (f !== web && !f.startsWith(web + sep) && f !== web + sep) { r.writeHead(403); return r.end(); }
  if (existsSync(f) && statSync(f).isDirectory()) f = join(f, 'index.html');
  if (!existsSync(f)) { r.writeHead(404); return r.end(); }
  const s = statSync(f), tag = `"${s.size}-${s.mtimeMs | 0}"`, ext = extname(f);
  r.setHeader('content-type', types[ext] ?? 'application/octet-stream'); r.setHeader('cache-control', 'no-cache'); r.setHeader('etag', tag);
  if (q.headers['if-none-match']?.includes(tag)) { r.writeHead(304); return r.end(); }
  if (/\.(js|mjs|json|html|wasm|ttf|otf|css)$/.test(ext) && /gzip/.test(q.headers['accept-encoding'] ?? '')) { r.setHeader('content-encoding', 'gzip'); r.setHeader('vary', 'accept-encoding'); return createReadStream(f).pipe(createGzip()).pipe(r); }
  createReadStream(f).pipe(r);
}).listen(PORT, '127.0.0.1');

const sleep = (ms) => new Promise((x) => setTimeout(x, ms));
const dns = new Resolver(); dns.setServers(['1.1.1.1', '8.8.8.8']); // không hỏi DNS trong nhà, vì nó nhớ câu trả lời "không có" khá lâu
/** Địa chỉ https do đường hầm cấp; đổi mỗi lần chạy lại. */
const once = () => new Promise((ok, no) => {
  const t = spawn(process.env.CLOUDFLARED ?? 'cloudflared', ['tunnel', '--no-autoupdate', '--url', `http://127.0.0.1:${PORT}`], { stdio: ['ignore', 'ignore', 'pipe'], windowsHide: true });
  kids.push(t);
  let log = '', live = false;
  const bad = (m) => { t.kill(); no(new Error(`${m}\n${log.split('\n').filter((l) => / ERR /.test(l)).slice(-4).join('\n')}`)); };
  const timer = setTimeout(() => bad('Đường hầm không mở được sau 40 giây'), 40_000);
  t.on('error', () => { clearTimeout(timer); no(new Error('Không chạy được cloudflared. Kiểm tra biến CLOUDFLARED.')); });
  t.on('exit', (c) => { if (live) { console.error(`Đường hầm đã đóng (mã ${c})`); stop(1); } });
  t.stderr.on('data', async (d) => {
    log = (log + d).slice(-20000);
    const m = /https:\/\/[a-z0-9-]+\.trycloudflare\.com/.exec(log);
    if (live || !m || !/Registered tunnel connection/.test(log)) return;
    live = true; clearTimeout(timer);
    // Có lúc Cloudflare cấp tên nhưng tên đó không vào DNS. Chỉ dùng khi tên đã có thật.
    for (let i = 0; i < 8; i++) { await sleep(4000); try { if ((await dns.resolve4(new URL(m[0]).hostname)).length) return ok(m[0]); } catch {/* chưa có, hỏi lại */} }
    live = false; bad(`Tên ${m[0]} không có trong DNS`);
  });
});
const tunnel = async () => { for (let i = 1; ; i++) try { return await once(); } catch (e) { console.error(`Lần ${i}: ${e.message}`); if (i === 3) throw new Error('Chưa mở được link. Thử lại sau ít phút.'); } };
/** Tailscale Funnel: địa chỉ https cố định theo tên máy. */
const funnel = async () => {
  const exe = process.env.TAILSCALE ?? (existsSync('C:/Program Files/Tailscale/tailscale.exe') ? 'C:/Program Files/Tailscale/tailscale.exe' : 'tailscale');
  let me; try { me = JSON.parse(execFileSync(exe, ['status', '--json'], { encoding: 'utf8', windowsHide: true, stdio: ['ignore', 'pipe', 'ignore'] })); } catch { throw new Error('Chưa thấy Tailscale. Cài Tailscale, đăng nhập, rồi chạy lại.'); }
  if (me.BackendState !== 'Running') throw new Error('Tailscale chưa đăng nhập hoặc đang tắt.');
  const host = me.Self.DNSName.replace(/\.$/, ''), t = spawn(exe, ['funnel', `http://127.0.0.1:${PORT}`], { stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true });
  kids.push(t); let log = ''; for (const o of [t.stdout, t.stderr]) o.on('data', (d) => { log += d; const m = /https:\/\/login\.tailscale\.com\/\S+/.exec(String(d)); if (m) console.log(`Mở trang này một lần để cho phép Funnel: ${m[0]}`); });
  t.on('exit', (c) => { console.error(`Tailscale Funnel đã đóng (mã ${c}). ${log.trim().slice(-500)}`); stop(1); });
  for (let i = 0; i < 900; i++) { await sleep(4000); try { if ((await dns.resolve4(host)).length && /Press Ctrl\+C|Available on the internet/i.test(log)) return `https://${host}`; } catch {/* tên mới cần ít phút */} }
  throw new Error(`Địa chỉ ${host} chưa có trên internet sau 1 giờ.`);
};
const healthy = async (port) => { try { return (await fetch(`http://127.0.0.1:${port}/health`)).ok; } catch { return false; } };
const wait = async (port, what) => { for (let i = 0; i < 150; i++) { if (await healthy(port)) return; await new Promise((x) => setTimeout(x, 200)); } throw new Error(`${what} không khởi động được`); };
try {
  if (!await healthy(8080)) { kids.push(spawn(process.execPath, ['scripts/dev.mjs'], { cwd: backend, stdio: 'ignore', windowsHide: true })); await wait(8080, 'Máy chủ'); }
  const base = thu ? `http://localhost:${PORT}` : await (cf ? tunnel() : funnel());
  if (existsSync(join(backend, '.env'))) process.loadEnvFile(join(backend, '.env'));
  const secrets = JSON.parse(readFileSync(join(backend, '.data', 'secrets.json'), 'utf8'));
  const api = spawn(process.execPath, ['--enable-source-maps', 'dist/src/main.js'], { cwd: backend, stdio: 'inherit', windowsHide: true, env: { ...secrets, ...process.env, PORT: String(API), HOST: '127.0.0.1', TRUST_PROXY: '1', PUBLIC_BASE_URL: `${base}/api`, DATA_DIR: '.data', DATABASE_URL: `postgres://tuber:tuber@127.0.0.1:${process.env.PG_PORT ?? 55432}/tuber`, REDIS_URL: `redis://127.0.0.1:${process.env.REDIS_PORT ?? 56379}` } });
  kids.push(api); api.on('exit', () => stop(1));
  await wait(API, 'API chia sẻ');
  console.log(`\nLINK CHIA SẺ: ${base}/?ma=${code}\nDùng với Netlify: đặt biến MAY_CHU = ${base} rồi dựng lại; link là <địa chỉ Netlify>/?ma=${code}\nGiữ cửa sổ này mở. Ctrl+C để ngừng chia sẻ.`);
} catch (e) { console.error(e.message); stop(1); }
