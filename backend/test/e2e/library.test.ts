import assert from 'node:assert/strict';
import { test } from 'node:test';
import { api, newUser, sleep, uniq, upload, User } from './util.js';

const watch = async (u: User, id: string, pos: number, wait = 1600) => {
  const { sessionId } = await api('POST', `/videos/${id}/play`, { token: u.token }); await sleep(wait);
  await api('POST', `/videos/${id}/progress`, { token: u.token, body: { sessionId, positionS: pos, watchedDeltaS: 4 } });
};

test('đồng bộ hai thiết bị: yêu thích, playlist, theo dõi, vị trí xem', async () => {
  const [author, u] = await Promise.all([newUser(), newUser()]); const v = await upload(author, 'land.mp4');
  const second = (await api('POST', '/auth/login', { body: { email: u.email, password: u.password } })).accessToken; // thiết bị 2
  await Promise.all([api('PUT', `/videos/${v.id}/like`, { token: u.token }), api('PUT', `/videos/${v.id}/like`, { token: second })]);
  await api('PUT', `/channels/${author.channelId}/subscription`, { token: u.token });
  const p = await api('POST', '/playlists', { token: u.token, body: { title: 'Xem sau' } });
  await api('PUT', `/playlists/${p.id}/items/${v.id}`, { token: u.token });
  await watch(u, v.id, 5.5);
  const d = await api('GET', `/videos/${v.id}`, { token: second });
  assert.deepEqual([d.liked, d.likeCount, d.channel.subscribed, d.positionS], [true, 1, true, 5.5]);
  assert.equal((await api('GET', '/me/playlists', { token: second })).items[0].count, 1);
  assert.equal((await api('GET', '/me/continue', { token: second })).items[0].id, v.id);
  await api('DELETE', `/videos/${v.id}/like`, { token: second });
  assert.equal((await api('GET', '/me/likes', { token: u.token })).items.length, 0);
});
test('thông báo khi kênh theo dõi có video mới', async () => {
  const [author, u] = await Promise.all([newUser(), newUser()]);
  await api('PUT', `/channels/${author.channelId}/subscription`, { token: u.token });
  await api('PUT', `/channels/${author.channelId}/subscription`, { token: author.token, expect: 403 });
  const v = await upload(author);
  let n: any; for (let i = 0; i < 20 && !(n = await api('GET', '/me/notifications', { token: u.token })).unread; i++) await sleep(100);
  assert.deepEqual([n.unread, n.items[0].videoId], [1, v.id]);
  await api('POST', '/me/notifications/read', { token: u.token, expect: 204 });
  assert.equal((await api('GET', '/me/notifications', { token: u.token })).unread, 0);
  assert.equal((await api('GET', '/me/subscriptions/feed', { token: u.token })).items[0].id, v.id);
});
test('playlist: riêng tư, người khác không sửa được', async () => {
  const [a, b] = await Promise.all([newUser(), newUser()]); const p = await api('POST', '/playlists', { token: a.token, body: { title: 'P' } });
  await api('GET', `/playlists/${p.id}`, { token: b.token, expect: 404 });
  await api('PATCH', `/playlists/${p.id}`, { token: a.token, body: { visibility: 'public' } });
  await api('GET', `/playlists/${p.id}`);
  await api('PATCH', `/playlists/${p.id}`, { token: b.token, body: { title: 'x' }, expect: 404 });
  await api('DELETE', `/playlists/${p.id}`, { token: b.token, expect: 404 });
});
test('bình luận: thêm, chủ kênh xóa được, người lạ thì không', async () => {
  const [a, b, c] = await Promise.all([newUser(), newUser('Bạn Xem'), newUser()]); const v = await upload(a);
  const m = await api('POST', `/videos/${v.id}/comments`, { token: b.token, body: { body: '<b>hay</b>' } });
  const l = await api('GET', `/videos/${v.id}/comments`, { token: b.token });
  assert.deepEqual([l.items[0].author, l.items[0].mine, l.items[0].body], ['Bạn Xem', true, '<b>hay</b>']);
  await api('DELETE', `/comments/${m.id}`, { token: c.token, expect: 404 });
  await api('DELETE', `/comments/${m.id}`, { token: a.token, expect: 204 });
});
test('đề xuất: theo sở thích, tắt cá nhân hóa, đặt lại, xóa và tắt lịch sử', async () => {
  const [author, other, u] = await Promise.all([newUser(), newUser(), newUser()]); const tag = uniq();
  const [seen, near, far] = await Promise.all([upload(author, 'silent.webm', { category: 'music', tags: tag }), upload(other, 'silent.webm', { category: 'music', tags: tag }), upload(other, 'silent.webm', { category: 'sports' })]);
  const rank = async () => { const f = await api('GET', '/feed?limit=50', { token: u.token }); const ids = f.items.map((i: any) => i.id); return { p: f.personalized, near: ids.indexOf(near.id), far: ids.indexOf(far.id), seen: ids.indexOf(seen.id), r: f.items.find((i: any) => i.id === near.id)?.reason }; };
  await api('PUT', `/videos/${seen.id}/like`, { token: u.token }); await watch(u, seen.id, 4, 2000);
  let r = await rank(); assert.ok(r.p && r.near < r.far && r.near < r.seen, JSON.stringify(r)); assert.ok(r.r);
  await api('POST', '/me/recommendations/reset', { token: u.token, expect: 204 });
  assert.equal((await rank()).r, undefined);
  await api('PATCH', '/me', { token: u.token, body: { interests: ['sports'] } });
  r = await rank(); assert.ok(r.far < r.near, JSON.stringify(r));
  await api('PATCH', '/me', { token: u.token, body: { interests: ['khong-co'] }, expect: 400 });
  await api('PATCH', '/me', { token: u.token, body: { personalization: false } });
  assert.equal((await rank()).p, false);
  assert.equal((await api('GET', '/me/history', { token: u.token })).items.length, 1);
  await api('DELETE', '/me/history', { token: u.token, expect: 204 });
  await api('PATCH', '/me', { token: u.token, body: { saveHistory: false } });
  await watch(u, near.id, 2);
  assert.equal((await api('GET', '/me/history', { token: u.token })).items.length, 0);
});
test('YouTube: chỉ trả siêu dữ liệu, hết hạn mức báo rõ', async () => {
  const r = await api('GET', '/youtube/search?q=mau');
  assert.deepEqual([r.items[0].id, r.items[0].durationS, r.items[0].viewCount, r.items[0].url], ['abc12345678', 3723, 42, 'https://www.youtube.com/watch?v=abc12345678']);
  assert.ok(!/googlevideo|\.m3u8|streamingData/i.test(JSON.stringify(r)));
  await api('GET', '/youtube/search?q=hetquota', { expect: 503 });
  const p = await api('GET', '/youtube/popular?category=music');
  assert.deepEqual([p.enabled, p.items.map((x: any) => x.id), p.nextPageToken], [true, ['abc12345678'], 'P2']);
  const sh = await api('GET', '/youtube/popular?kind=short'); // dọc và ngắn chưa đủ: YouTube phải xếp là Shorts; hỏi lỗi thì tính là chưa xác định
  assert.deepEqual([sh.items.map((x: any) => `${x.id} ${x.kind}`), sh.unverified], [['videodoc001 short'], 1]);
  assert.deepEqual((await api('GET', '/youtube/search?q=mau&kind=short')).items, []);
  assert.deepEqual(r.items[0].permissions, { background: false, download: false, share: true, expiresAt: null });
  const rel = (await api('GET', '/youtube/related?id=nguonvideo1')).items.map((x: any) => x.id); // cùng kênh; bỏ video dọc và video cấm nhúng
  assert.ok(rel.includes('cungkenh001') && !rel.includes('cungkenh002') && !rel.includes('camnhung001') && !rel.includes('nguonvideo1'), String(rel));
  assert.equal((await api('GET', '/youtube/popular?category=food')).items.length, 0);
});

test('Nhạc tự do: tìm, chỉ nhận giấy phép Creative Commons, bài đúng thứ tự, chặn mục ngoài bộ đã duyệt', async () => {
  const r = await api('GET', '/free-music?q=' + encodeURIComponent('Mùa) OR x:(hè'));
  assert.deepEqual([r.items.length, r.items[0].title, r.items[0].artist, r.items[0].license, r.nextPage], [1, 'Album mua or x he', 'Nghệ sĩ A', 'CC BY-NC 4.0', 2]);
  const a = await api('GET', '/free-music/alb1');
  assert.deepEqual(a.tracks.map((t: any) => [t.title, t.durationS, t.channel.name, t.url]), [['Một', 61.4, 'C', 'https://archive.org/download/alb1/a.mp3'], ['Hai', 125, 'Nghệ sĩ A', 'https://archive.org/download/alb1/b%202.mp3']]);
  assert.equal(a.tracks[0].permissions.background, true);
  const c = await fetch(a.coverUrl); assert.deepEqual([c.status, c.headers.get('content-type'), await c.text()], [200, 'image/jpeg', 'anh']);
  await api('GET', '/free-music/khongbia/cover', { expect: 404 });
  await api('GET', '/free-music/ngoai', { expect: 404 }); await api('GET', '/free-music/la', { expect: 404 });
  await api('GET', '/free-music?genre=la', { expect: 400 }); await api('GET', '/free-music?q=sap', { expect: 502 });
});
