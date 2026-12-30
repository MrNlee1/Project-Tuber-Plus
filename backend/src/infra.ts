import { Global, Injectable, Module, OnModuleDestroy } from '@nestjs/common';
import type { ThrottlerStorage } from '@nestjs/throttler';
import { Redis } from 'ioredis';
import { readdir, readFile } from 'node:fs/promises';
import { join } from 'node:path';
import pg from 'pg';
import { config } from './config.js';

export type Row = Record<string, any>;
export type Tx = { q<T extends Row = Row>(sql: string, args?: unknown[]): Promise<T[]> };

@Injectable()
export class Db implements OnModuleDestroy, Tx {
  readonly pool = new pg.Pool({ connectionString: config.databaseUrl, max: 20 });
  constructor() {
    this.pool.on('error', (e) => console.error('pg pool', e.message));
  }
  async q<T extends Row = Row>(sql: string, args: unknown[] = []): Promise<T[]> {
    return (await this.pool.query(sql, args)).rows as T[];
  }
  async one<T extends Row = Row>(sql: string, args: unknown[] = []): Promise<T | undefined> {
    return (await this.q<T>(sql, args))[0];
  }
  async tx<T>(fn: (t: Tx) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      const r = await fn({ q: async (s, a = []) => (await c.query(s, a)).rows as any });
      await c.query('COMMIT');
      return r;
    } catch (e) {
      await c.query('ROLLBACK').catch(() => {});
      throw e;
    } finally {
      c.release();
    }
  }
  async migrate(dir = join(process.cwd(), 'migrations')): Promise<string[]> {
    const applied: string[] = [];
    await this.tx(async (t) => {
      await t.q('SELECT pg_advisory_xact_lock(727001)');
      await t.q('CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, at timestamptz DEFAULT now())');
      const done = new Set((await t.q('SELECT name FROM schema_migrations')).map((r) => r.name));
      for (const f of (await readdir(dir)).filter((x) => x.endsWith('.sql')).sort()) {
        if (done.has(f)) continue;
        await t.q(await readFile(join(dir, f), 'utf8'));
        await t.q('INSERT INTO schema_migrations(name) VALUES ($1)', [f]);
        applied.push(f);
      }
    });
    return applied;
  }
  async onModuleDestroy() {
    await this.pool.end();
  }
}

@Injectable()
export class Cache implements OnModuleDestroy {
  readonly redis = new Redis(config.redisUrl, { maxRetriesPerRequest: 2 });
  constructor() {
    this.redis.on('error', (e: Error) => console.error('redis', e.message));
  }
  async onModuleDestroy() {
    this.redis.disconnect();
  }
}

/** Giới hạn tần suất dùng chung giữa nhiều tiến trình API. */
@Injectable()
export class RedisThrottlerStorage implements ThrottlerStorage {
  constructor(private readonly cache: Cache) {}
  async increment(key: string, ttl: number, limit: number, _block: number, name: string) {
    const [hits, pttl] = (await this.cache.redis.eval(
      `local n=redis.call('INCR',KEYS[1]) if n==1 then redis.call('PEXPIRE',KEYS[1],ARGV[1]) end return {n,redis.call('PTTL',KEYS[1])}`,
      1, `rl:${name}:${key}`, ttl,
    )) as [number, number];
    const s = Math.ceil(Math.max(pttl, 0) / 1000);
    return { totalHits: hits, timeToExpire: s, isBlocked: hits > limit, timeToBlockExpire: hits > limit ? s : 0 };
  }
}

@Global()
@Module({ providers: [Db, Cache, RedisThrottlerStorage], exports: [Db, Cache, RedisThrottlerStorage] })
export class InfraModule {}
