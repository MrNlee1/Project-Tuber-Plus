// Chia sẻ TuBer Plus đang chạy trên máy này cho người thân qua một link https, dùng được trên điện thoại.
//   node deploy/chia-se.mjs                 mở đường hầm cloudflared (cần có cloudflared.exe, đặt đường dẫn ở CLOUDFLARED)
//   node deploy/chia-se.mjs --thu           chỉ chạy tại http://localhost:5180 để kiểm thử
// Web và API chung một địa chỉ: / là web, /api là máy chủ. Chỉ ai có link kèm mã mới vào được. Tắt chương trình là link ngừng.
import { spawn } from 'node:child_process';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { createReadStream, existsSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { Resolver } from 'node:dns/promises';
import { createServer, request } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createGzip } from 'node:zlib';
const at = (p) => fileURLToPath(new URL(p, import.meta.url)), web = at('../app/build/web-share'), backend = at('../backend');
const PORT = 5180, API = 8081, thu = process.argv.includes('--thu');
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
const misses = new Map(); // chống dò mã

createServer((q, r) => {
  const ip = String(q.headers['cf-connecting-ip'] ?? q.socket.remoteAddress), u = new URL(q.url, 'http://x');
  r.setHeader('x-robots-tag', 'noindex, nofollow'); r.setHeader('x-content-type-options', 'nosniff'); r.setHeader('referrer-policy', 'strict-origin-when-cross-origin');
  const ma = u.searchParams.get('ma'), cookie = /(?:^|; )ve=([0-9a-f]{64})/.exec(q.headers.cookie ?? '')?.[1];
  if (!(cookie && same(cookie, pass))) {
    const m = misses.get(ip) ?? { n: 0, at: Date.now() };
    if (Date.now() - m.at > 600_000) { m.n = 0; m.at = Date.now(); }
    if (ma && m.n < 20 && same(ma, code)) { r.setHeader('set-cookie', `ve=${pass}; Path=/; Max-Age=2592000; HttpOnly; SameSite=Lax${thu ? '' : '; Secure'}`); r.writeHead(302, { location: '/' }); return r.end(); }
    if (ma) { m.n++; misses.set(ip, m); }
    r.writeHead(403, { 'content-type': 'text/html; charset=utf-8' });
    return r.end('<!DOCTYPE html><meta name="viewport" content="width=device-width"><body style="font:17px sans-serif;padding:32px;background:#0e1012;color:#fff">Link này cần mã. Hãy mở đúng link đầy đủ mà bạn nhận được.');
  }
  if (u.pathname === '/api' || u.pathname.startsWith('/api/')) {
    const headers = { ...q.headers, host: `127.0.0.1:${API}`, 'x-forwarded-for': ip }; delete headers.cookie; delete headers.origin; // cùng địa chỉ với web nên không cần CORS
    const x = request({ host: '127.0.0.1', port: API, method: q.method, path: q.url.slice(4) || '/', headers }, (a) => { r.writeHead(a.statusCode, a.headers); a.pipe(r); });
    x.on('error', () => { if (!r.headersSent) r.writeHead(502); r.end(); });
    r.on('close', () => x.destroy());
    return q.pipe(x);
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
const healthy = async (port) => { try { return (await fetch(`http://127.0.0.1:${port}/health`)).ok; } catch { return false; } };
const wait = async (port, what) => { for (let i = 0; i < 150; i++) { if (await healthy(port)) return; await new Promise((x) => setTimeout(x, 200)); } throw new Error(`${what} không khởi động được`); };
try {
  if (!await healthy(8080)) { kids.push(spawn(process.execPath, ['scripts/dev.mjs'], { cwd: backend, stdio: 'ignore', windowsHide: true })); await wait(8080, 'Máy chủ'); }
  const base = thu ? `http://localhost:${PORT}` : await tunnel();
  if (existsSync(join(backend, '.env'))) process.loadEnvFile(join(backend, '.env'));
  const secrets = JSON.parse(readFileSync(join(backend, '.data', 'secrets.json'), 'utf8'));
  const api = spawn(process.execPath, ['--enable-source-maps', 'dist/src/main.js'], { cwd: backend, stdio: 'inherit', windowsHide: true, env: { ...secrets, ...process.env, PORT: String(API), HOST: '127.0.0.1', TRUST_PROXY: '1', PUBLIC_BASE_URL: `${base}/api`, DATA_DIR: '.data', DATABASE_URL: `postgres://tuber:tuber@127.0.0.1:${process.env.PG_PORT ?? 55432}/tuber`, REDIS_URL: `redis://127.0.0.1:${process.env.REDIS_PORT ?? 56379}` } });
  kids.push(api); api.on('exit', () => stop(1));
  await wait(API, 'API chia sẻ');
  console.log(`\nLINK CHIA SẺ: ${base}/?ma=${code}\nGiữ cửa sổ này mở. Ctrl+C để ngừng chia sẻ.`);
} catch (e) { console.error(e.message); stop(1); }
