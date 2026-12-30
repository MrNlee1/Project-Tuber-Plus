// npm run dev: Postgres + Redis + API kèm worker tại http://localhost:8080. Dữ liệu ở .data/
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { startStack } from './stack.mjs';
if (existsSync('.env')) process.loadEnvFile('.env'); // khóa riêng của bạn, không đưa vào git
mkdirSync('.data', { recursive: true });
if (!existsSync('.data/secrets.json')) writeFileSync('.data/secrets.json', JSON.stringify({ JWT_SECRET: randomBytes(32).toString('hex'), MEDIA_SECRET: randomBytes(32).toString('hex') }));
const stack = await startStack({ dir: '.data', persistent: true, pgPort: Number(process.env.PG_PORT ?? 55432), redisPort: Number(process.env.REDIS_PORT ?? 56379) });
const api = spawn(process.execPath, ['--enable-source-maps', 'dist/src/main.js'], { stdio: 'inherit', env: { ...JSON.parse(readFileSync('.data/secrets.json', 'utf8')), ...process.env, ...stack.env } });
const stop = async () => { api.kill(); await stack.stop(); process.exit(0); };
process.on('SIGINT', stop); process.on('SIGTERM', stop); api.on('exit', stop);
