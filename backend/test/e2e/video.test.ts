import assert from 'node:assert/strict';
import { test } from 'node:test';
import { api, newUser, sleep, uniq, upload, uploadRaw } from './util.js';

test('MP4 720p: HLS nhiều mức, segment và thumbnail tải được', async () => {
  const u = await newUser(); const v = await upload(u, 'land.mp4', { tags: 'Thử, HLS' });
  assert.deepEqual(v.playback.renditions.map((r: any) => r.name), ['720p', '480p', '360p']);
  assert.equal(v.kind, 'video'); assert.deepEqual(v.tags, ['thử', 'hls']); assert.ok(Math.abs(v.durationS - 6) < 0.2);
  const sound = await fetch(v.playback.audioUrl, { headers: { range: 'bytes=0-99' } }); // điện thoại phát file này khi tắt màn hình
  assert.equal(sound.status, 206); assert.equal(sound.headers.get('content-type'), 'audio/mp4');
  const master = await (await fetch(v.playback.hlsUrl)).text();
  assert.equal(master.match(/#EXT-X-STREAM-INF/g)?.length, 3);
  const pl = new URL(master.split('\n').find((l) => l.trim().endsWith('index.m3u8'))!.trim(), v.playback.hlsUrl);
  const text = await (await fetch(pl)).text(); assert.match(text, /#EXT-X-ENDLIST/);
  const seg = await fetch(new URL(text.split('\n').find((l) => l.trim().endsWith('.m4s'))!.trim(), pl), { headers: { range: 'bytes=0-99' } });
  assert.equal(seg.status, 206); assert.equal((await seg.arrayBuffer()).byteLength, 100);
  const jpg = await fetch(v.thumbnailUrl); assert.equal(jpg.headers.get('content-type'), 'image/jpeg');
});
test('video dọc thành video ngắn; WebM không tiếng vẫn xử lý được', async () => {
  const u = await newUser(); const [a, b] = await Promise.all([upload(u, 'tall.mp4'), upload(u, 'silent.webm')]);
  assert.equal(a.kind, 'short'); assert.equal(b.kind, 'video');
});
test('từ chối: file giả, playlist độc hại, thiếu xác nhận quyền, chưa đăng nhập', async () => {
  const u = await newUser();
  await uploadRaw(u, 'fake.mp4', {}, 400);
  await uploadRaw(u, 'evil.mp4', {}, 400);
  await uploadRaw(u, 'silent.webm', { rightsConfirmed: '' }, 400);
  await uploadRaw(u, 'silent.webm', { rightsBasis: 'khong-biet' }, 400);
  await uploadRaw({ ...u, token: '' }, 'silent.webm', {}, 401);
  assert.equal((await api('GET', '/me/videos', { token: u.token })).items.length, 0);
});
test('quyền riêng tư: video private, sửa/xóa của người khác, media không ký', async () => {
  const [a, b] = await Promise.all([newUser(), newUser()]); const v = await upload(a, 'silent.webm', { visibility: 'private' });
  await api('GET', `/videos/${v.id}`, { expect: 404 });
  await api('GET', `/videos/${v.id}`, { token: b.token, expect: 404 });
  await api('PUT', `/videos/${v.id}/like`, { token: b.token, expect: 404 });
  await api('POST', `/videos/${v.id}/comments`, { token: b.token, body: { body: 'x' }, expect: 404 });
  await api('PATCH', `/videos/${v.id}`, { token: a.token, body: { visibility: 'public' } });
  await api('GET', `/videos/${v.id}`);
  await api('PATCH', `/videos/${v.id}`, { token: b.token, body: { title: 'chiếm' }, expect: 403 });
  await api('DELETE', `/videos/${v.id}`, { token: b.token, expect: 403 });
  const u = new URL(v.playback.hlsUrl);
  for (const p of [`/media/9999999999-${'0'.repeat(32)}/${v.id}/hls/master.m3u8`, `${u.pathname.replace('hls/master.m3u8', '')}..%2f..%2fsecrets.json`, `/media/${v.id}/hls/master.m3u8`])
    assert.equal((await fetch(u.origin + p)).status, 403, p);
});
test('lượt xem: phải xem thật, không cộng dồn, không khai khống', async () => {
  const [a, b] = await Promise.all([newUser(), newUser()]); const v = await upload(a); // 4 giây, ngưỡng 2 giây
  const { sessionId } = await api('POST', `/videos/${v.id}/play`, { token: b.token });
  const send = (s: string, d: number, pos = 3) => api('POST', `/videos/${v.id}/progress`, { token: b.token, body: { sessionId: s, positionS: pos, watchedDeltaS: d } });
  assert.equal((await send(sessionId, 3600)).counted, false);
  await sleep(1500);
  assert.equal((await send(sessionId, 3600)).counted, true);
  const again = await api('POST', `/videos/${v.id}/play`, { token: b.token }); await sleep(1500);
  assert.equal((await send(again.sessionId, 4)).counted, false);
  assert.equal((await api('GET', `/videos/${v.id}`)).viewCount, 1);
  await api('POST', `/videos/${v.id}/progress`, { body: { sessionId: '3f2b8c1e-5d4a-4b6f-9a7e-1c2d3e4f5a6b', positionS: 0, watchedDeltaS: 1 }, expect: 404 });
});
test('phụ đề: thêm, tải về, từ chối rác và mã ngôn ngữ xấu', async () => {
  const u = await newUser(); const v = await upload(u);
  await api('PUT', `/videos/${v.id}/subtitles/vi`, { token: u.token, body: { label: 'Tiếng Việt', text: '1\n00:00:00,000 --> 00:00:01,000\nXin chào' }, expect: 204 });
  const d = await api('GET', `/videos/${v.id}`); assert.equal(d.playback.subtitles[0].label, 'Tiếng Việt');
  assert.match(await (await fetch(d.playback.subtitles[0].url)).text(), /Xin chào/);
  await api('PUT', `/videos/${v.id}/subtitles/vi`, { token: u.token, body: { label: 'x', text: 'rác' }, expect: 400 });
  await api('PUT', `/videos/${v.id}/subtitles/..%2Fx`, { token: u.token, body: { label: 'x', text: 'rác' }, expect: 400 });
});
test('báo cáo bản quyền và xóa video', async () => {
  const u = await newUser(); const v = await upload(u);
  await api('POST', `/videos/${v.id}/report`, { body: { reason: 'copyright', detail: 'của tôi' }, expect: 204 });
  await api('DELETE', `/videos/${v.id}`, { token: u.token, expect: 204 });
  assert.equal((await fetch(v.playback.hlsUrl)).status, 404);
});
test('tìm kiếm: không dấu, gõ dở, sai chính tả nhẹ, ký tự đặc biệt, không lộ video ẩn', async () => {
  const u = await newUser(); const k = uniq();
  const [v, hidden] = await Promise.all([upload(u, 'silent.webm', { title: `Khám phá Đường phố Sài Gòn ${k}` }), upload(u, 'silent.webm', { title: `Bí mật ${k}`, visibility: 'unlisted' })]);
  const find = async (q: string) => (await api('GET', `/search?${new URLSearchParams({ q })}`)).items.map((i: any) => i.id);
  assert.deepEqual(await find(`duong pho ${k}`), [v.id]);
  assert.deepEqual(await find(`Sài Gò ${k}`), [v.id]);
  assert.ok((await find('kham pha duong fho sai gon')).includes(v.id));
  assert.ok(!(await find(`bi mat ${k}`)).includes(hidden.id));
  assert.ok(!(await find(`Bí mật ${k}`)).includes(hidden.id));
  for (const q of ["'; DROP TABLE videos;--", '& | ! ( :*', '%_\\']) await find(q);
});
test('tên bắt đầu bằng Đ hoặc chữ hoa có dấu: tìm được cả video lẫn kênh', async () => {
  const u = await newUser(), k = uniq(), v = await upload(u, 'silent.webm', { title: `ĐƯỜNG ĐẾN ĐỈNH NÚI ỐC ĐẢO ${k}` }); await api('PATCH', '/me', { token: u.token, body: { name: `Đường Ốc ${k}` } });
  const find = (q: string) => api('GET', `/search?${new URLSearchParams({ q })}`);
  assert.ok((await find(`duong den dinh ${k}`)).items.some((i: any) => i.id === v.id)); assert.ok((await find('duong denn dinh nui oc')).items.some((i: any) => i.id === v.id));
  assert.deepEqual((await find(`duong oc ${k}`)).channels.map((c: any) => c.name), [`Đường Ốc ${k}`]);
});
