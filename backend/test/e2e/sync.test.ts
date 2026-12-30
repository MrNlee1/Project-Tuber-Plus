import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { api, newUser, uniq, upload, User } from './util.js';

const iso = (ms = 0) => new Date(Date.now() + ms).toISOString();
const op = (type: string, o: object = {}, ms = 0) => ({ op: randomUUID(), type, at: iso(ms), ...o });
const sync = async (token: string, ops: object[], deviceId = 'thiet-bi-1', sentAt = iso()) => (await api('POST', '/me/sync', { token, body: { deviceId, sentAt, ops } })).results.map((r: any) => r.status);
const second = async (u: User) => (await api('POST', '/auth/login', { body: { email: u.email, password: u.password } })).accessToken as string;
const yt = (id: string) => ({ source: 'youtube', id });
const [A, B, C, D] = ['videoytaaa1', 'videoytbbb2', 'videoytccc3', 'videoytddd4'].map(yt);
const ids = async (t: string, p: string) => (await api('GET', `/playlists/${p}`, { token: t })).items.map((i: any) => i.id);

test('ngoại tuyến lâu rồi gửi một lượt; gửi lại không chạy hai lần', async () => {
  const u = await newUser(), pl = randomUUID();
  const ops = [op('playlist.create', { playlist: pl, title: 'Ngoại tuyến', description: 'mô tả' }, -9000), op('playlist.add', { playlist: pl, ...A }, -8000), op('playlist.add', { playlist: pl, ...B }, -7000), op('like', { ...A, on: true }, -6000), op('progress', { ...A, positionS: 100 }, -5000)];
  assert.deepEqual(await sync(u.token, ops), Array(5).fill('applied'));
  assert.deepEqual(await sync(u.token, ops), Array(5).fill('applied')); // mạng rớt trước khi nhận kết quả
  assert.deepEqual(await ids(u.token, pl), [A.id, B.id]);
  const h = (await api('GET', '/me/history', { token: u.token })).items;
  assert.deepEqual(h.map((x: any) => [x.id, x.source, x.positionS, x.completed]), [[A.id, 'youtube', 100, false]]);
  assert.equal((await api('GET', '/me/continue', { token: u.token })).items[0].id, A.id);
  assert.deepEqual(await api('GET', `/me/youtube/${A.id}`, { token: u.token }), { liked: true, positionS: 100 });
});
test('hai thiết bị sửa cùng playlist: không mất phần của ai', async () => {
  const u = await newUser(), t2 = await second(u), pl = randomUUID();
  await sync(u.token, [op('playlist.create', { playlist: pl, title: 'Chung' }), ...[A, B, C].map((v) => op('playlist.add', { playlist: pl, ...v }))]);
  await sync(u.token, [op('playlist.edit', { playlist: pl, title: 'Tên từ máy 1' }), op('playlist.move', { playlist: pl, ...C, after: null })]);
  assert.deepEqual(await sync(t2, [op('playlist.edit', { playlist: pl, description: 'Mô tả từ máy 2' }), op('playlist.add', { playlist: pl, ...D }), op('playlist.drop', { playlist: pl, ...A })], 'thiet-bi-2'), ['applied', 'applied', 'applied']);
  const p = await api('GET', `/playlists/${pl}`, { token: u.token });
  assert.deepEqual([p.title, p.description, p.items.map((i: any) => i.id)], ['Tên từ máy 1', 'Mô tả từ máy 2', [C.id, B.id, D.id]]);
  assert.deepEqual(await sync(u.token, [op('playlist.move', { playlist: pl, ...D, after: B }), op('playlist.move', { playlist: pl, ...D, after: A }), op('playlist.move', { playlist: pl, ...B, after: D })]), ['applied', 'stale', 'applied']);
  assert.deepEqual(await ids(u.token, pl), [C.id, D.id, B.id]);
  assert.deepEqual(await sync(t2, [op('playlist.remove', { playlist: pl })], 'thiet-bi-2'), ['applied']);
  assert.deepEqual(await sync(u.token, [op('playlist.add', { playlist: pl, ...A }), op('playlist.create', { playlist: pl, title: 'x' })]), ['gone', 'gone']);
});
test('thao tác cũ đến muộn không đè lên thay đổi mới', async () => {
  const u = await newUser();
  await sync(u.token, [op('progress', { ...A, positionS: 300 }, -1000), op('like', { ...A, on: false }, -1000)]);
  assert.deepEqual(await sync(u.token, [op('progress', { ...A, positionS: 20 }, -60_000), op('like', { ...A, on: true }, -60_000)], 'thiet-bi-2'), ['stale', 'stale']);
  assert.equal((await api('GET', '/me/history', { token: u.token })).items[0].positionS, 300);
  assert.equal((await api('GET', '/me/likes', { token: u.token })).items.length, 0);
  await sync(u.token, [op('history.clear')]);
  assert.deepEqual(await sync(u.token, [op('progress', { ...B, positionS: 9 }, -30_000)]), ['stale']); // lịch sử đã xóa không quay lại
  assert.deepEqual(await sync(u.token, [op('progress', { ...B, positionS: 9 })]), ['applied']);
  await api('PATCH', '/me', { token: u.token, body: { saveHistory: false } });
  assert.deepEqual(await sync(u.token, [op('progress', { ...C, positionS: 9 })]), ['off']);
});
test('đồng hồ thiết bị lệch một ngày vẫn đúng thứ tự', async () => {
  const u = await newUser(), day = 86_400_000;
  await sync(u.token, [op('setting', { key: 'theme', value: 'light' }, -5000)]);
  await sync(u.token, [op('setting', { key: 'theme', value: 'system' }, day)], 'thiet-bi-2', iso(day));
  assert.deepEqual(await sync(u.token, [op('setting', { key: 'theme', value: 'dark' }, -3000), op('setting', { key: 'mat-khau', value: 'x' })]), ['stale', 'rejected']);
  assert.equal((await api('GET', '/me', { token: u.token })).settings.theme, 'system');
});
test('hàng đợi của thiết bị khác xem được, của mình không bị ghi đè', async () => {
  const u = await newUser();
  await sync(u.token, [op('queue', { data: { items: [A], index: 0 } })], 'thiet-bi-1'); await sync(u.token, [op('queue', { data: { items: [B, C], index: 1 } })], 'thiet-bi-2');
  assert.deepEqual((await api('GET', '/me/queue?device=thiet-bi-1', { token: u.token })).queue.data.items, [B, C]);
  assert.deepEqual((await api('GET', '/me/queue?device=thiet-bi-2', { token: u.token })).queue.data.items, [A]);
});
test('từ chối dữ liệu xấu, không động vào dữ liệu người khác', async () => {
  const [a, b] = await Promise.all([newUser(), newUser()]), pl = randomUUID();
  await sync(a.token, [op('playlist.create', { playlist: pl, title: 'Của A' })]);
  assert.deepEqual(await sync(b.token, [op('playlist.edit', { playlist: pl, title: 'B' }), op('playlist.add', { playlist: pl, ...A }), op('playlist.remove', { playlist: pl }), op('like', { source: 'youtube', id: "a'; DROP--", on: true }), op('la'), { op: 'x' }, op('like', { source: 'youtube', id: 'camnhung001', on: true }), op('progress', { ...A, positionS: -1 })]),
    ['gone', 'gone', 'gone', 'rejected', 'rejected', 'rejected', 'rejected', 'rejected']);
  assert.equal((await api('GET', `/playlists/${pl}`, { token: a.token })).title, 'Của A');
  await api('POST', '/me/sync', { body: { deviceId: 'thiet-bi-1', sentAt: iso(), ops: [] }, expect: 401 });
  await api('POST', '/me/sync', { token: b.token, body: { deviceId: 'thiet-bi-1', sentAt: iso(), ops: Array(101).fill(op('la')) }, expect: 400 });
});
test('yêu thích: tìm, sắp xếp, trộn hai nguồn, không trùng', async () => {
  const u = await newUser(), v = await upload(u, 'silent.webm', { title: 'Đường về nhà' });
  await api('PUT', `/videos/${v.id}/like`, { token: u.token }); await api('PUT', `/videos/${A.id}/like`, { token: u.token }); await api('PUT', `/videos/${A.id}/like`, { token: u.token });
  const l = async (q: string) => (await api('GET', `/me/likes?${q}`, { token: u.token })).items.map((x: any) => x.id);
  assert.deepEqual(await l(''), [A.id, v.id]); assert.deepEqual(await l('sort=oldest'), [v.id, A.id]); assert.deepEqual(await l('sort=title'), [v.id, A.id]);
  assert.deepEqual(await l('q=duong'), [v.id]); assert.deepEqual(await l('q=%25'), [A.id, v.id].slice(0, 2));
  await api('DELETE', `/videos/${A.id}/like`, { token: u.token }); assert.deepEqual(await l(''), [v.id]);
});
test('quyền: hết hạn cấp phép thì ẩn, nội dung cấp phép mặc định không phát nền; video ngắn do người đăng chọn', async () => {
  const [u, w] = await Promise.all([newUser(), newUser()]), tag = `q${uniq()}`;
  const [v, tall] = await Promise.all([upload(u, 'silent.webm', { rightsBasis: 'licensed', rightsNote: 'hợp đồng', title: tag }), upload(u, 'tall.mp4', { title: `${tag} doc` })]);
  assert.deepEqual([v.permissions.background, v.permissions.download, tall.permissions.background, tall.kind], [false, false, true, 'short']);
  const find = async (k = '') => (await api('GET', `/search?q=${tag}${k}`)).items.map((x: any) => x.id).sort();
  assert.deepEqual([await find('&kind=video'), await find('&kind=short'), (await find()).length], [[v.id], [tall.id], 2]);
  await api('PATCH', `/videos/${v.id}`, { token: u.token, body: { kind: 'short' }, expect: 400 });
  await api('PATCH', `/videos/${tall.id}`, { token: u.token, body: { kind: 'video' } }); assert.deepEqual(await find('&kind=short'), []);
  await api('PATCH', `/videos/${v.id}`, { token: u.token, body: { licenseExpiresAt: iso(-1000) } });
  await api('GET', `/videos/${v.id}`, { token: w.token, expect: 404 }); await api('GET', `/videos/${v.id}`, { token: u.token });
  assert.deepEqual(await find(), [tall.id]);
});
