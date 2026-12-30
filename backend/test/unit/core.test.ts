import assert from 'node:assert/strict';
import { test } from 'node:test';
process.env.JWT_SECRET = 'x'.repeat(32); process.env.MEDIA_SECRET = 'y'.repeat(32);
const { checkMediaToken, hashPassword, mediaToken, verifyPassword } = await import('../../src/security.js');
const { ladder, toVtt } = await import('../../src/transcode.js');
const { searchTokens } = await import('../../src/feed.js');
const { isoDuration, isVerticalShort, looksShort, playableHere, rankRelated } = await import('../../src/youtube.js');

test('mật khẩu: băm có muối, đúng/sai', async () => {
  const [a, b] = await Promise.all([hashPassword('mật-khẩu-dài'), hashPassword('mật-khẩu-dài')]);
  assert.notEqual(a, b);
  assert.equal(await verifyPassword('mật-khẩu-dài', a), true);
  assert.equal(await verifyPassword('mật-khẩu-dàI', a), false);
});
test('token media: đúng video, hết hạn, bị sửa', () => {
  const id = '11111111-1111-1111-1111-111111111111', now = 1_800_000_000, t = mediaToken(id, now);
  assert.ok(checkMediaToken(t, id, now + 11 * 3600));
  assert.ok(!checkMediaToken(t, id, now + 25 * 3600));
  assert.ok(!checkMediaToken(t, id.replace('1', '2'), now));
  assert.ok(!checkMediaToken(`9999999999-${t.split('-')[1]}`, id, now));
  assert.ok(!checkMediaToken('rác', id, now));
});
test('thang chất lượng: không phóng to, đúng tỉ lệ, số chẵn', () => {
  assert.deepEqual(ladder(1920, 1080).map((r) => r.name), ['1080p', '720p', '480p', '360p']);
  assert.deepEqual(ladder(1080, 1920)[1], { name: '720p', width: 720, height: 1280, bitrateK: 2600 });
  assert.deepEqual(ladder(320, 240).map((r) => r.name), ['240p']);
  for (const r of ladder(1366, 768)) assert.equal((r.width % 2) + (r.height % 2), 0);
});
test('phụ đề: SRT sang VTT, bỏ thẻ, từ chối rác', () => {
  const v = toVtt('\uFEFF1\r\n00:00:01,000 --> 00:00:02,500\r\n<script>x</script><b>Chào</b>\r\n');
  assert.match(v, /^WEBVTT\n\n00:00:01\.000 --> 00:00:02\.500\nxChào\n$/);
  assert.throws(() => toVtt('không có gì'));
});
test('tách từ khóa tiếng Việt, loại toán tử', () => {
  assert.deepEqual(searchTokens('  Đường Hà Nội & | ! :* 2024 '), ['duong', 'ha', 'noi', '2024']);
  assert.deepEqual(searchTokens('!!!'), []);
});
test('thời lượng ISO 8601', () => { assert.equal(isoDuration('PT1H2M3S'), 3723); assert.equal(isoDuration('P1DT1S'), 86401); assert.equal(isoDuration('x'), 0); });
test('YouTube: chỉ nhận video được phép phát ở đây', () => {
  const v = (o: any = {}) => ({ snippet: o.snippet, contentDetails: o.cd, status: { embeddable: true, privacyStatus: 'public', uploadStatus: 'processed', ...o.status } });
  assert.ok(playableHere(v(), 'VN'));
  assert.ok(playableHere(v({ cd: { regionRestriction: { allowed: ['VN'] } } }), 'VN'));
  assert.ok(playableHere(v({ cd: { regionRestriction: { blocked: ['US'] } } }), 'VN'));
  for (const bad of [{ status: { embeddable: false } }, { status: { privacyStatus: 'private' } }, { cd: { regionRestriction: { blocked: ['VN'] } } }, { cd: { regionRestriction: { allowed: ['US'] } } }, { cd: { contentRating: { ytRating: 'ytAgeRestricted' } } }, { snippet: { liveBroadcastContent: 'upcoming' } }]) assert.ok(!playableHere(v(bad), 'VN'), JSON.stringify(bad));
});
test('YouTube: video ngắn là video dọc, tối đa 3 phút', () => {
  const v = (duration: string, w: string, h: string) => isVerticalShort({ contentDetails: { duration }, player: { embedWidth: w, embedHeight: h } });
  assert.deepEqual([v('PT3M', '405', '720'), v('PT3M1S', '405', '720'), v('PT30S', '1280', '720'), v('P0D', '405', '720'), isVerticalShort({ contentDetails: { duration: 'PT30S' } })], [true, false, false, false, false]);
});
test('YouTube: video tiếp theo phải liên quan', () => {
  const v = (id: string, title: string, channelId: string, categoryId = '10', short = false) => ({ id, snippet: { title, channelId, categoryId }, contentDetails: { duration: 'PT30S' }, player: short ? { embedWidth: '405', embedHeight: '720' } : { embedWidth: '1280', embedHeight: '720' } });
  const src = v('s', 'Tìm Em - Quốc Thiên | Live Concert Skynote', 'A');
  const out = rankRelated(src, [v('la', 'Trộm chó và cái kết', 'B'), v('kenh', 'Hậu trường buổi diễn', 'A'), v('cung', 'Khóc Thầm - Quốc Thiên | Live Concert Skynote', 'A'), v('khac', 'Quốc Thiên hát live tại Skynote', 'C'), v('trung', 'Tìm em - Quốc Thiên | live concert skynote', 'D'), v('doc', 'Quốc Thiên Skynote', 'A', '10', true), v('motchu', 'Em trai say hi', 'E'), src]);
  assert.deepEqual(new Set(out.map((x) => x.id)), new Set(['cung', 'khac', 'kenh']));
  assert.equal(out[0].id, 'cung');
});
test('video ngắn không lọt vào danh sách video thường', () => {
  const v = (id: string, duration: string, w: string, h: string, title = `Bài hát mùa xuân ${id}`) => ({ id, snippet: { title, channelId: 'A', categoryId: '10' }, contentDetails: { duration }, player: { embedWidth: w, embedHeight: h } });
  const pool = [v('ngang', 'PT4M', '1280', '720'), v('doc', 'PT50S', '405', '720'), v('vuong', 'PT50S', '720', '720'), v('the', 'PT50S', '1280', '720', 'Hài hước #Shorts'), v('docdai', 'PT9M', '405', '720')];
  assert.deepEqual(pool.map(looksShort), [false, true, true, true, false]);
  assert.deepEqual(rankRelated(v('goc', 'PT40S', '405', '720', 'Bài gốc'), pool, false).map((i: any) => i.id).sort(), ['docdai', 'ngang']); // đang xem video ngắn, danh sách vẫn là video thường
});
