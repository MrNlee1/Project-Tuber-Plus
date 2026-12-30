import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
export const BASE = process.env.BASE!;
export const FX = process.env.FX!;
export const uniq = () => randomBytes(5).toString('hex');
export const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
export type User = { token: string; refresh: string; email: string; channelId: string; password: string };
export async function api(method: string, path: string, o: { token?: string; body?: unknown; expect?: number; raw?: boolean } = {}): Promise<any> {
  const form = o.body instanceof FormData;
  const r = await fetch(BASE + path, { method, headers: { ...(o.token ? { authorization: `Bearer ${o.token}` } : {}), ...(o.body && !form ? { 'content-type': 'application/json' } : {}) }, body: form ? (o.body as FormData) : o.body ? JSON.stringify(o.body) : undefined });
  const text = await r.text();
  assert.equal(r.status, o.expect ?? (r.ok ? r.status : 200), `${method} ${path} -> ${r.status} ${text.slice(0, 300)}`);
  return text && !o.raw ? JSON.parse(text) : text;
}
export async function newUser(name = 'Người Thử'): Promise<User> {
  const email = `${uniq()}@example.test`, password = `pw-${uniq()}-${uniq()}`;
  const t = await api('POST', '/auth/register', { body: { email, password, name } });
  const me = await api('GET', '/me', { token: t.accessToken });
  return { token: t.accessToken, refresh: t.refreshToken, email, password, channelId: me.channelId };
}
export async function uploadRaw(u: User, file: string, f: Record<string, string> = {}, expect = 201) {
  const form = new FormData();
  const fields: Record<string, string> = { title: `Video ${uniq()}`, category: 'tech', rightsBasis: 'own', rightsConfirmed: 'true', ...f };
  for (const [k, v] of Object.entries(fields)) if (v !== '') form.set(k, v);
  form.set('file', new Blob([await readFile(join(FX, file))]), file);
  return api('POST', '/videos', { token: u.token, body: form, expect });
}
export async function upload(u: User, file = 'silent.webm', f: Record<string, string> = {}): Promise<any> {
  const { id } = await uploadRaw(u, file, f);
  for (let i = 0; i < 240; i++) {
    const v = await api('GET', `/videos/${id}`, { token: u.token });
    if (v.status === 'ready') return v;
    assert.notEqual(v.status, 'failed', v.error);
    await sleep(250);
  }
  throw new Error('xử lý video quá lâu');
}
