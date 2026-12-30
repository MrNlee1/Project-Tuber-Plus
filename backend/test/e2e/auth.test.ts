import assert from 'node:assert/strict';
import { test } from 'node:test';
import pg from 'pg';
import { api, BASE, newUser, uniq, upload } from './util.js';

/** Lùi mốc đã dùng của các refresh token để khỏi chờ hết 60 giây. */
async function age(email: string) {
  const c = new pg.Client(process.env.DATABASE_URL); await c.connect();
  await c.query(`UPDATE refresh_tokens SET used_at=used_at-interval '2 minutes' WHERE used_at IS NOT NULL AND user_id=(SELECT id FROM users WHERE email=$1)`, [email]); await c.end();
}

test('đăng ký: từ chối mật khẩu ngắn, email trùng, trường lạ', async () => {
  const u = await newUser();
  await api('POST', '/auth/register', { body: { email: `${uniq()}@example.test`, password: 'ngan', name: 'Ab' }, expect: 400 });
  await api('POST', '/auth/register', { body: { email: u.email.toUpperCase(), password: 'mat-khau-dai-1', name: 'Ab' }, expect: 409 });
  await api('POST', '/auth/register', { body: { email: `${uniq()}@example.test`, password: 'mat-khau-dai-1', name: 'Ab', isAdmin: true }, expect: 400 });
});
test('đăng nhập đúng/sai cho cùng một thông báo', async () => {
  const u = await newUser();
  await api('POST', '/auth/login', { body: { email: u.email, password: u.password }, expect: 200 });
  const a = await api('POST', '/auth/login', { body: { email: u.email, password: 'sai' }, expect: 401 });
  const b = await api('POST', '/auth/login', { body: { email: `${uniq()}@example.test`, password: 'sai' }, expect: 401 });
  assert.equal(a.message, b.message);
});
test('refresh xoay vòng; dùng lại token cũ thì thu hồi cả chuỗi', async () => {
  const u = await newUser();
  const n = await api('POST', '/auth/refresh', { body: { refreshToken: u.refresh } });
  await api('GET', '/me', { token: n.accessToken });
  const n2 = await api('POST', '/auth/refresh', { body: { refreshToken: n.refreshToken } });
  await age(u.email);
  await api('POST', '/auth/refresh', { body: { refreshToken: u.refresh }, expect: 401 });
  await api('POST', '/auth/refresh', { body: { refreshToken: n2.refreshToken }, expect: 401 });
});
test('hai tab làm mới cùng lúc, hoặc mất phản hồi giữa chừng: không bị đăng xuất', async () => {
  const u = await newUser(), go = (t: string, expect = 200) => api('POST', '/auth/refresh', { body: { refreshToken: t }, expect });
  const [a, b] = await Promise.all([go(u.refresh), go(u.refresh)]);
  await Promise.all([go(a.refreshToken), go(b.refreshToken)]);
  const w = await newUser(), lost = await go(w.refresh); await age(w.email); // client không nhận được phản hồi này
  const again = await go(w.refresh); await go(again.refreshToken);
  await go(lost.refreshToken, 401); // token bị mất mà có người dùng: thu hồi cả chuỗi
  await go(again.refreshToken, 401);
});
test('danh sách phiên, đăng xuất một thiết bị', async () => {
  const u = await newUser(); const other = await api('POST', '/auth/login', { body: { email: u.email, password: u.password } });
  const l = (await api('GET', '/me/sessions', { token: u.token })).items;
  assert.deepEqual([l.length, l.filter((s: any) => s.current).length], [2, 1]);
  const id = l.find((s: any) => !s.current).id;
  await api('DELETE', `/me/sessions/${id}`, { token: (await newUser()).token, expect: 404 });
  await api('DELETE', `/me/sessions/${id}`, { token: u.token, expect: 204 });
  await api('GET', '/me', { token: other.accessToken, expect: 401 }); await api('GET', '/me', { token: u.token }); // có hiệu lực ngay
  await api('POST', '/auth/refresh', { body: { refreshToken: other.refreshToken }, expect: 401 });
  await api('POST', '/auth/refresh', { body: { refreshToken: u.refresh } });
});
test('đăng xuất làm refresh token mất hiệu lực', async () => {
  const u = await newUser();
  await api('POST', '/auth/logout', { body: { refreshToken: u.refresh }, expect: 204 }); await api('GET', '/me', { token: u.token, expect: 401 });
  await api('POST', '/auth/refresh', { body: { refreshToken: u.refresh }, expect: 401 });
});
test('JWT giả (alg none, chữ ký sai) bị từ chối', async () => {
  const b = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const p = b({ sub: '11111111-1111-1111-1111-111111111111', iss: 'tuber-plus', exp: 9999999999 });
  await api('GET', '/me', { token: `${b({ alg: 'none', typ: 'JWT' })}.${p}.`, expect: 401 });
  await api('GET', '/me', { token: `${b({ alg: 'HS256', typ: 'JWT' })}.${p}.AAAA`, expect: 401 });
  await api('GET', '/me', { expect: 401 });
});
test('header bảo mật và CORS', async () => {
  const r = await fetch(`${BASE}/health`, { headers: { origin: 'https://evil.example' } });
  assert.equal(r.headers.get('access-control-allow-origin'), null);
  assert.equal(r.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(r.headers.get('x-powered-by'), null);
  assert.ok(r.headers.get('content-security-policy'));
});
test('xóa tài khoản cần mật khẩu và xóa luôn video', async () => {
  const u = await newUser(); const v = await upload(u);
  await api('DELETE', '/me', { token: u.token, body: { password: 'sai-mat-khau' }, expect: 403 });
  await api('DELETE', '/me', { token: u.token, body: { password: u.password }, expect: 204 });
  await api('GET', `/videos/${v.id}`, { expect: 404 });
  assert.equal((await fetch(v.playback.hlsUrl)).status, 404);
  await api('POST', '/auth/login', { body: { email: u.email, password: u.password }, expect: 401 });
});
