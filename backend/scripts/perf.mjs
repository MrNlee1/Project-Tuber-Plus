// Đo độ trễ API trên stack riêng với 10.000 video giả lập trong DB. Chạy khoảng 40 giây.
import pg from 'pg';
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { cpus, tmpdir } from 'node:os';
import { join } from 'node:path';
import { freePort, startStack, waitHealthy } from './stack.mjs';
const dir = mkdtempSync(join(tmpdir(), 'tuber-perf-')), stack = await startStack({ dir, persistent: true }), port = await freePort(), base = `http://127.0.0.1:${port}`;
const api = spawn(process.execPath, ['dist/src/main.js'], { stdio: 'ignore', env: { ...process.env, ...stack.env, JWT_SECRET: 'p'.repeat(32), MEDIA_SECRET: 'q'.repeat(32), PORT: String(port), PUBLIC_BASE_URL: base, DATA_DIR: join(dir, 'data'), RATE_LIMIT_SCALE: '100000' } });
try {
  await waitHealthy(base);
  const reg = await (await fetch(`${base}/auth/register`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email: 'p@example.test', password: 'perf-password-1', name: 'Perf' }) })).json();
  const db = new pg.Client({ connectionString: stack.env.DATABASE_URL }); await db.connect();
  await db.query(`INSERT INTO users(email,password_hash) SELECT 'u'||g||'@example.test','x' FROM generate_series(1,200) g`);
  await db.query(`INSERT INTO channels(owner_id,handle,name) SELECT id,'h'||row_number() OVER (),'Kênh '||row_number() OVER () FROM users WHERE password_hash='x'`);
  await db.query(`WITH ch AS (SELECT array_agg(id) a FROM channels), w AS (SELECT ARRAY['nấu','ăn','du','lịch','Sài','Gòn','Hà','Nội','bóng','đá','lập','trình','guitar','phim','hoạt','hình','khoa','học','vũ','trụ'] w), cs AS (SELECT array_agg(slug) s FROM categories)
    INSERT INTO videos(channel_id,title,category,tags,status,rights_basis,rights_confirmed_at,duration_s,width,height,view_count,published_at)
    SELECT a[1+g%200], w[1+(random()*19)::int]||' '||w[1+(random()*19)::int]||' '||w[1+(random()*19)::int]||' '||g, s[1+g%12], ARRAY[w[1+g%20]], 'ready','own',now(),60+g%900,1280,720,(random()*1e6)::int,now()-g*interval '20 min'
    FROM generate_series(1,10000) g, ch, w, cs`);
  await db.query(`INSERT INTO watch_history(user_id,video_id,position_s,watched_s) SELECT (SELECT id FROM users WHERE email='p@example.test'), id, 30, 50 FROM videos ORDER BY random() LIMIT 300`);
  await db.query('ANALYZE');
  const id = (await db.query('SELECT id FROM videos LIMIT 1')).rows[0].id; await db.end();
  const auth = { authorization: `Bearer ${reg.accessToken}` };
  const cases = [['Trang chủ (khách)', '/feed', {}], ['Trang chủ (cá nhân hóa)', '/feed', auth], ['Tìm kiếm không dấu', '/search?q=du%20lich%20sai%20gon', {}], ['Tìm kiếm sai chính tả', '/search?q=lap%20trihn', {}], ['Chi tiết video', `/videos/${id}`, auth], ['Video liên quan', `/videos/${id}/related`, {}]];
  console.log(`CPU: ${cpus()[0].model} · 10.000 video · 20 kết nối đồng thời · 5 giây mỗi mục`);
  for (const [name, path, headers] of cases) {
    const t = []; let err = 0; for (let i = 0; i < 20; i++) await (await fetch(base + path, { headers, signal: AbortSignal.timeout(5000) })).arrayBuffer();
    const end = performance.now() + 5000;
    await Promise.all(Array.from({ length: 20 }, async () => { while (performance.now() < end) { const s = performance.now(); const r = await fetch(base + path, { headers, signal: AbortSignal.timeout(5000) }); await r.arrayBuffer(); if (!r.ok) err++; t.push(performance.now() - s); } }));
    t.sort((a, b) => a - b); const q = (p) => t[Math.floor(t.length * p)].toFixed(0);
    console.log(`${name.padEnd(26)} ${(t.length / 5).toFixed(0).padStart(5)} req/s  p50 ${q(.5)} ms  p95 ${q(.95)} ms  p99 ${q(.99)} ms  lỗi ${err}`);
    if (err || Number(q(.95)) > 1000) process.exitCode = 1; // ngưỡng hồi quy: p95 dưới 1 giây
  }
} finally { api.kill(); await stack.stop(); for (let i = 0; i < 10; i++) { try { rmSync(dir, { recursive: true, force: true }); break; } catch { await new Promise((r) => setTimeout(r, 300)); } } }
