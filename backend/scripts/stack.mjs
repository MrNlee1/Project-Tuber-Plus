// Dựng PostgreSQL và Redis cục bộ cho phát triển/kiểm thử, không cần Docker.
import EmbeddedPostgres from 'embedded-postgres';
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import { createServer } from 'node:net';
import { join } from 'node:path';

export const freePort = () => new Promise((ok) => { const s = createServer().listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => ok(p)); }); });

export async function startStack({ dir, persistent, pgPort, redisPort }) {
  mkdirSync(dir, { recursive: true });
  pgPort ??= await freePort(); redisPort ??= await freePort();
  const pgDir = join(dir, 'pg');
  const pg = new EmbeddedPostgres({ databaseDir: pgDir, user: 'tuber', password: 'tuber', port: pgPort, persistent, initdbFlags: ['--encoding=UTF8', '--locale=C'], onLog: () => {}, onError: (e) => process.env.DEBUG_PG && console.error(String(e)) });
  if (!existsSync(join(pgDir, 'PG_VERSION'))) await pg.initialise();
  await pg.start();
  await pg.createDatabase('tuber').catch((e) => { if (!/exist/.test(String(e?.message ?? e))) throw e; });
  const bin = process.env.REDIS_SERVER ?? 'redis-server';
  const redis = spawn(bin, ['--port', String(redisPort), '--bind', '127.0.0.1', '--save', '', '--appendonly', 'no'], { cwd: dir, stdio: 'ignore', windowsHide: true });
  await new Promise((ok, fail) => { redis.once('error', fail); redis.once('exit', (c) => fail(new Error(`redis thoát mã ${c}`))); setTimeout(ok, 700); });
  return {
    env: { DATABASE_URL: `postgres://tuber:tuber@127.0.0.1:${pgPort}/tuber`, REDIS_URL: `redis://127.0.0.1:${redisPort}` },
    async stop() { redis.removeAllListeners('exit'); redis.kill(); await pg.stop(); },
  };
}
export async function waitHealthy(base, ms = 20000) {
  for (const end = Date.now() + ms; Date.now() < end; await new Promise((r) => setTimeout(r, 200))) {
    try { if ((await fetch(`${base}/health`)).ok) return; } catch {}
  }
  throw new Error('API không khởi động được');
}
