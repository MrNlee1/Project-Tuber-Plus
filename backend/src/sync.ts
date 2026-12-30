import { BadRequestException, Body, Controller, Get, HttpCode, HttpException, Injectable, Logger, Module, NotFoundException, Post, Query, Req } from '@nestjs/common';
import { ApiBearerAuth, ApiProperty, ApiTags } from '@nestjs/swagger';
import { ArrayMaxSize, IsArray, IsISO8601, Matches } from 'class-validator';
import type { Request } from 'express';
import { AuthUser, deviceName, Me } from './auth.js';
import { Db, Row, Tx } from './infra.js';
import { V, VideoModule, videoJson, VideoService } from './videos.js';
import { YoutubeModule, YoutubeService } from './youtube.js';

export type Ref = { source: 'tuber' | 'youtube'; id: string };
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i, YT = /^[\w-]{11}$/, DAY = 86_400_000;
export function ref(source: unknown, id: unknown): Ref {
  if (source === 'tuber' && typeof id === 'string' && UUID.test(id)) return { source, id: id.toLowerCase() };
  if (source === 'youtube' && typeof id === 'string' && YT.test(id)) return { source, id };
  throw new BadRequestException('Mã video không hợp lệ');
}
/** Mã của ứng dụng là UUID, mã YouTube dài 11 ký tự: đủ để nhận ra nguồn từ đường dẫn. */
export const refOf = (id: string) => ref(UUID.test(id) ? 'tuber' : 'youtube', id);
const keyOf = (r: Ref) => `${r.source}:${r.id}`;
const uuid = (x: unknown) => { if (typeof x !== 'string' || !UUID.test(x)) throw new BadRequestException('Mã không hợp lệ'); return x.toLowerCase(); };
const text = (x: unknown, max: number, min = 0) => { const s = typeof x === 'string' ? x.trim() : ''; if (s.length < min || s.length > max) throw new BadRequestException('Nội dung quá dài hoặc trống'); return s; };
const SETTINGS: Record<string, (v: unknown) => boolean> = {
  autoNext: (v) => typeof v === 'boolean', theme: (v) => ['light', 'dark', 'system'].includes(v as string), subLang: (v) => v === null || (typeof v === 'string' && /^[a-zA-Z-]{2,12}$/.test(v)),
};

/** Thư viện cá nhân cho cả hai nguồn. API thường và hàng đồng bộ cùng đi qua đây để theo chung một bộ quy tắc xung đột. */
@Injectable()
export class LibService {
  constructor(private readonly db: Db, private readonly videos: VideoService, private readonly yt: YoutubeService) {}

  /** Ghi mốc thay đổi; false nếu đã có thay đổi mới hơn từ thiết bị khác. */
  private async mark(t: Tx, u: string, kind: string, key: string, at: Date) {
    return (await t.q(`INSERT INTO lib_marks VALUES ($1,$2,$3,$4) ON CONFLICT (user_id,kind,key) DO UPDATE SET at=excluded.at WHERE lib_marks.at<=excluded.at RETURNING 1`, [u, kind, key, at])).length > 0;
  }
  /** Video phải tồn tại và người dùng được phép xem. Gọi ngoài transaction vì có thể cần hỏi YouTube. */
  async ensure(r: Ref, u: string) {
    if (r.source === 'tuber') { await this.videos.visible(r.id, u); return; }
    const have = await this.db.one('SELECT 1 FROM ext_videos WHERE id=$1', [r.id]);
    if (have) return;
    const [m] = await this.yt.meta([r.id]);
    if (!m) throw new NotFoundException('Video YouTube không còn hoặc không cho phát ở đây');
    await this.db.q('INSERT INTO ext_videos(id,meta) VALUES ($1,$2) ON CONFLICT (id) DO UPDATE SET meta=excluded.meta,fetched_at=now()', [r.id, JSON.stringify(m)]);
  }

  async like(t: Tx, u: string, r: Ref, on: boolean, at: Date) {
    if (!(await this.mark(t, u, 'like', keyOf(r), at))) return 'stale';
    if (r.source === 'youtube') await t.q(on ? 'INSERT INTO yt_likes VALUES ($1,$2,$3) ON CONFLICT DO NOTHING' : 'DELETE FROM yt_likes WHERE user_id=$1 AND video_id=$2 AND $3::timestamptz IS NOT NULL', [u, r.id, at]);
    else if (on) await t.q(`WITH i AS (INSERT INTO likes VALUES ($1,$2,$3) ON CONFLICT DO NOTHING RETURNING 1) UPDATE videos SET like_count=like_count+1 WHERE id=$2 AND EXISTS (SELECT 1 FROM i)`, [u, r.id, at]);
    else await t.q(`WITH d AS (DELETE FROM likes WHERE user_id=$1 AND video_id=$2 RETURNING 1) UPDATE videos SET like_count=like_count-1 WHERE id=$2 AND EXISTS (SELECT 1 FROM d)`, [u, r.id]);
    return 'applied';
  }

  /** Vị trí xem mới nhất thắng; mục đã xóa sau thời điểm xem thì không hiện lại. */
  async progress(t: Tx, u: string, r: Ref, pos: unknown, at: Date) {
    if (typeof pos !== 'number' || !(pos >= 0 && pos < 1e6)) throw new BadRequestException('Vị trí xem không hợp lệ');
    if (!(await t.q('SELECT 1 FROM users WHERE id=$1 AND save_history', [u])).length) return 'off';
    if ((await t.q(`SELECT 1 FROM lib_marks WHERE user_id=$1 AND kind='history' AND key IN ($2,'*') AND at>=$3`, [u, keyOf(r), at])).length) return 'stale';
    const rows = r.source === 'youtube'
      ? await t.q(`INSERT INTO yt_history SELECT $1,$2,$3,$4 ON CONFLICT (user_id,video_id) DO UPDATE SET position_s=excluded.position_s,updated_at=excluded.updated_at WHERE yt_history.updated_at<=excluded.updated_at RETURNING 1`, [u, r.id, pos, at])
      : await t.q(`INSERT INTO watch_history(user_id,video_id,position_s,updated_at) SELECT $1,id,least($3::float8,coalesce(duration_s,$3::float8)),$4 FROM videos WHERE id=$2
          ON CONFLICT (user_id,video_id) DO UPDATE SET position_s=excluded.position_s,updated_at=excluded.updated_at WHERE watch_history.updated_at<=excluded.updated_at RETURNING 1`, [u, r.id, pos, at]);
    return rows.length ? 'applied' : 'stale';
  }
  async forget(t: Tx, u: string, r: Ref | null, at: Date) {
    await this.mark(t, u, 'history', r ? keyOf(r) : '*', at);
    if (!r || r.source === 'tuber') await t.q('DELETE FROM watch_history WHERE user_id=$1 AND ($2::uuid IS NULL OR video_id=$2) AND updated_at<=$3', [u, r?.id ?? null, at]);
    if (!r || r.source === 'youtube') await t.q('DELETE FROM yt_history WHERE user_id=$1 AND ($2::text IS NULL OR video_id=$2) AND updated_at<=$3', [u, r?.id ?? null, at]);
    if (!r) await t.q(`DELETE FROM view_sessions WHERE viewer_key=$1 AND (counted_at IS NULL OR counted_at<now()-interval '6 hours')`, [`u:${u}`]);
    return 'applied';
  }

  /** Khóa playlist rồi tăng phiên bản. null nghĩa là đã bị xóa hoặc không phải của người này. */
  private async touch(t: Tx, u: string, id: string) { return (await t.q('UPDATE playlists SET updated_at=now(),version=version+1 WHERE id=$1 AND user_id=$2 RETURNING id,version', [id, u]))[0]; }
  async createPlaylist(t: Tx, u: string, d: Row, at: Date) {
    const id = d.playlist == null ? null : uuid(d.playlist);
    if (id && (await t.q(`SELECT 1 FROM lib_marks WHERE user_id=$1 AND kind='playlist' AND key=$2`, [u, id])).length) return 'gone';
    const [r] = await t.q(`INSERT INTO playlists(id,user_id,title,description,visibility,created_at) VALUES (coalesce($1,gen_random_uuid()),$2,$3,$4,$5,$6) ON CONFLICT (id) DO NOTHING RETURNING id,title,description,visibility,version`,
      [id, u, text(d.title, 100, 1), text(d.description, 1000), d.visibility === 'public' ? 'public' : 'private', at]);
    return r ?? 'duplicate';
  }
  async editPlaylist(t: Tx, u: string, idRaw: unknown, d: Row, at: Date) {
    const id = uuid(idRaw);
    if (!(await this.touch(t, u, id))) return 'gone';
    let out: string = 'stale';
    for (const [k, v] of Object.entries({ title: d.title == null ? null : text(d.title, 100, 1), description: d.description == null ? null : text(d.description, 1000), visibility: ['public', 'private'].includes(d.visibility) ? d.visibility : null })) {
      if (v == null || !(await this.mark(t, u, `playlist.${k}`, id, at))) continue; // từng trường riêng: máy này đổi tên, máy kia đổi mô tả thì giữ cả hai
      await t.q(`UPDATE playlists SET ${k}=$2 WHERE id=$1`, [id, v]);
      out = 'applied';
    }
    return out;
  }
  async removePlaylist(t: Tx, u: string, idRaw: unknown, at: Date) {
    const id = uuid(idRaw);
    if (!(await t.q('DELETE FROM playlists WHERE id=$1 AND user_id=$2 RETURNING 1', [id, u])).length) return 'gone';
    await this.mark(t, u, 'playlist', id, at);
    return 'applied';
  }
  async item(t: Tx, u: string, idRaw: unknown, r: Ref, on: boolean, at: Date) {
    const id = uuid(idRaw), col = r.source === 'tuber' ? 'video_id' : 'yt_id';
    if (!(await this.touch(t, u, id))) return 'gone';
    if (!(await this.mark(t, u, 'item', `${id}|${keyOf(r)}`, at))) return 'stale';
    await t.q(on ? `INSERT INTO playlist_items(playlist_id,${col}) VALUES ($1,$2) ON CONFLICT DO NOTHING` : `DELETE FROM playlist_items WHERE playlist_id=$1 AND ${col}=$2`, [id, r.id]);
    return 'applied';
  }
  /** Dời một video tới sau video khác. Gửi thao tác thay vì cả danh sách, nên hai máy cùng sửa không ghi đè nhau. */
  async move(t: Tx, u: string, idRaw: unknown, r: Ref, after: Ref | null) {
    const id = uuid(idRaw);
    if (!(await this.touch(t, u, id))) return 'gone';
    const keys = (await t.q(`SELECT coalesce('tuber:'||video_id::text,'youtube:'||yt_id) AS k FROM playlist_items WHERE playlist_id=$1 ORDER BY position`, [id])).map((x) => x.k as string);
    const at = keys.indexOf(keyOf(r));
    if (at < 0) return 'gone';
    keys.splice(at, 1);
    const to = after ? keys.indexOf(keyOf(after)) : -1;
    if (after && to < 0) return 'stale'; // mốc đã bị máy khác xóa: giữ thứ tự hiện có
    keys.splice(to + 1, 0, keyOf(r));
    await t.q(`UPDATE playlist_items p SET position=x.o FROM unnest($2::text[]) WITH ORDINALITY x(k,o) WHERE p.playlist_id=$1 AND coalesce('tuber:'||p.video_id::text,'youtube:'||p.yt_id)=x.k`, [id, keys]);
    return 'applied';
  }

  /** Chạy một thao tác từ API thường, thời điểm là bây giờ. */
  now<T>(f: (t: Tx, at: Date) => Promise<T>) { return this.db.tx(async (t) => f(t, (await t.q('SELECT now() AS n'))[0].n)); }

  /** Danh sách trộn hai nguồn, phân trang ở SQL rồi mới lấy chi tiết. `sql` trả về source, id và các cột phụ. */
  async list(sql: string, args: unknown[], u: string | undefined) {
    const rows = await this.db.q(sql, args);
    const own = rows.filter((r) => r.source === 'tuber').map((r) => r.id), ext = rows.filter((r) => r.source === 'youtube').map((r) => r.id);
    const [a, b] = await Promise.all([own.length ? this.db.q(`SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id WHERE v.id=ANY($1)`, [own]) : [], this.external(ext)]);
    const by = new Map<string, any>([...a.map((r) => [`tuber:${r.id}`, videoJson(r)] as const), ...b.map((m) => [`youtube:${m.id}`, m] as const)]);
    return { items: rows.flatMap((r) => { const v = by.get(`${r.source}:${r.id}`); return v ? [{ ...v, ...(r.position_s != null ? { positionS: r.position_s, completed: v.durationS ? r.position_s >= 0.95 * v.durationS : false } : {}), ...(r.at ? { at: r.at } : {}) }] : []; }) };
  }
  private async external(ids: string[]) {
    if (!ids.length) return [];
    const rows = await this.db.q('SELECT id,meta,fetched_at FROM ext_videos WHERE id=ANY($1)', [ids]);
    const old = rows.filter((r) => Date.now() - r.fetched_at.getTime() > 25 * DAY);
    if (old.length) {
      const fresh = await this.yt.meta(old.map((r) => r.id)).catch(() => null);
      for (const r of old) {
        const m = fresh?.find((x: any) => x.id === r.id);
        if (m) r.meta = m;
        else if (fresh || Date.now() - r.fetched_at.getTime() > 29 * DAY) r.meta = { source: 'youtube', kind: 'video', id: r.id, title: 'Video YouTube không còn khả dụng', status: fresh ? 'gone' : 'ready', url: `https://www.youtube.com/watch?v=${r.id}` };
        else continue;
        if (m || fresh) await this.db.q('UPDATE ext_videos SET meta=$2,fetched_at=now() WHERE id=$1', [r.id, JSON.stringify(r.meta)]);
        else await this.db.q('UPDATE ext_videos SET meta=$2 WHERE id=$1', [r.id, JSON.stringify(r.meta)]); // hết hạn lưu: chỉ giữ mã, lần sau hỏi lại
      }
    }
    return rows.map((r) => r.meta);
  }

  private needs(o: Row): Ref | null { return (o.type === 'like' && o.on) || o.type === 'progress' || o.type === 'playlist.add' ? ref(o.source, o.id) : null; }
  private apply(t: Tx, u: string, o: Row, at: Date, dev: { id: string; name: string }): Promise<unknown> {
    const v = () => ref(o.source, o.id);
    switch (o.type) {
      case 'like': return this.like(t, u, v(), o.on === true, at);
      case 'progress': return this.progress(t, u, v(), o.positionS, at);
      case 'history.remove': return this.forget(t, u, v(), at);
      case 'history.clear': return this.forget(t, u, null, at);
      case 'playlist.create': return this.createPlaylist(t, u, o, at).then((r) => (typeof r === 'string' ? r : 'applied'));
      case 'playlist.edit': return this.editPlaylist(t, u, o.playlist, o, at);
      case 'playlist.remove': return this.removePlaylist(t, u, o.playlist, at);
      case 'playlist.add': return this.item(t, u, o.playlist, v(), true, at);
      case 'playlist.drop': return this.item(t, u, o.playlist, v(), false, at);
      case 'playlist.move': return this.move(t, u, o.playlist, v(), o.after ? ref(o.after.source, o.after.id) : null);
      case 'setting': return (async () => {
        if (!SETTINGS[o.key]?.(o.value)) throw new BadRequestException('Cài đặt không hợp lệ');
        if (!(await this.mark(t, u, 'setting', o.key, at))) return 'stale';
        await t.q('UPDATE users SET settings=settings||$2::jsonb WHERE id=$1', [u, JSON.stringify({ [o.key]: o.value })]);
        return 'applied';
      })();
      case 'queue': return (async () => { // mỗi thiết bị giữ hàng đợi của mình; máy khác chỉ lấy về khi người dùng bấm
        const s = JSON.stringify(o.data ?? null);
        if (s === 'null' || s.length > 200_000) throw new BadRequestException('Hàng đợi không hợp lệ');
        await t.q('INSERT INTO user_queues VALUES ($1,$2,$3,$4,$5) ON CONFLICT (user_id,device_id) DO UPDATE SET data=excluded.data,device=excluded.device,updated_at=excluded.updated_at WHERE user_queues.updated_at<=excluded.updated_at', [u, dev.id, dev.name, s, at]);
        return 'applied';
      })();
    }
    throw new BadRequestException('Thao tác không được hỗ trợ');
  }

  async sync(u: string, d: SyncDto, name: string) {
    const skew = Date.now() - Date.parse(d.sentAt), results: Row[] = []; // bù đồng hồ lệch của thiết bị
    for (const o of d.ops) {
      const id = o?.op;
      try {
        uuid(id);
        const seen = await this.db.one('SELECT result FROM sync_ops WHERE user_id=$1 AND op_id=$2', [u, id]);
        if (seen) { results.push({ op: id, status: seen.result }); continue; }
        const at = new Date(Math.min(Date.now(), Date.parse(o.at) + skew));
        if (Number.isNaN(at.getTime())) throw new BadRequestException('Thiếu thời điểm');
        const r = this.needs(o);
        if (r) await this.ensure(r, u);
        results.push({ op: id, status: await this.db.tx(async (t) => {
          if (!(await t.q('INSERT INTO sync_ops(user_id,op_id) VALUES ($1,$2) ON CONFLICT DO NOTHING RETURNING 1', [u, id])).length) return 'duplicate';
          const s = await this.apply(t, u, o, at, { id: d.deviceId, name });
          await t.q('UPDATE sync_ops SET result=$3 WHERE user_id=$1 AND op_id=$2', [u, id, JSON.stringify(s)]);
          return s;
        }) });
      } catch (e: any) {
        const s = e instanceof HttpException ? e.getStatus() : 500;
        if (s >= 500 && !(e instanceof HttpException)) Logger.error(`sync ${o?.type}: ${e.message}`);
        results.push({ op: id, status: s >= 500 ? 'retry' : 'rejected', message: s >= 500 ? undefined : e.message });
        if (s >= 500) break; // giữ đúng thứ tự: thao tác sau có thể dựa vào thao tác này
      }
    }
    await this.db.q(`DELETE FROM sync_ops WHERE user_id=$1 AND at<now()-interval '90 days'`, [u]);
    return { results };
  }
}

export class SyncDto {
  @ApiProperty() @Matches(/^[\w-]{8,64}$/) deviceId: string;
  @ApiProperty({ description: 'Giờ của thiết bị lúc gửi, để bù đồng hồ lệch' }) @IsISO8601() sentAt: string;
  @ApiProperty({ type: [Object], description: 'Mỗi mục: op (UUID), type, at và dữ liệu của thao tác' }) @IsArray() @ArrayMaxSize(100) ops: any[];
}
class DeviceDto { @ApiProperty() @Matches(/^[\w-]{8,64}$/) device: string; }

@ApiTags('Đồng bộ')
@ApiBearerAuth()
@Controller('me')
export class SyncController {
  constructor(private readonly lib: LibService, private readonly db: Db) {}
  @HttpCode(200) @Post('sync') sync(@Me() u: AuthUser, @Body() d: SyncDto, @Req() r: Request) { return this.lib.sync(u.id, d, deviceName(r.headers['user-agent'])); }
  /** Hàng đợi mới nhất của thiết bị khác. */
  @Get('queue') async queue(@Me() u: AuthUser, @Query() d: DeviceDto) {
    return { queue: (await this.db.one(`SELECT device,data,updated_at AS "updatedAt" FROM user_queues WHERE user_id=$1 AND device_id<>$2 AND updated_at>now()-interval '30 days' ORDER BY updated_at DESC LIMIT 1`, [u.id, d.device])) ?? null };
  }
}

@Module({ imports: [VideoModule, YoutubeModule], controllers: [SyncController], providers: [LibService], exports: [LibService] })
export class SyncModule {}
