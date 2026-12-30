// Máy chủ tĩnh cho bản web đã build, chỉ để chạy thử cục bộ.
import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('../app/build/web', import.meta.url));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.ttf': 'font/ttf', '.otf': 'font/otf' };
createServer((q, r) => {
  let f = normalize(join(root, decodeURIComponent(new URL(q.url, 'http://x').pathname)));
  if (f !== root && !f.startsWith(root + sep)) { r.statusCode = 403; return r.end(); }
  if (existsSync(f) && statSync(f).isDirectory()) f = join(f, 'index.html');
  if (!existsSync(f)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', types[extname(f)] ?? 'application/octet-stream'); r.setHeader('cache-control', 'no-cache');
  createReadStream(f).pipe(r);
}).listen(Number(process.env.PORT ?? 5173), '127.0.0.1');
