import {
  BadRequestException, Body, Controller, Delete, ForbiddenException, Get, HttpCode, Injectable, Module, NotFoundException,
  OnApplicationBootstrap, OnModuleDestroy, Param, ParseUUIDPipe, Patch, Post, Put, Query, Req, UploadedFile, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiConsumes, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Queue, Worker } from 'bullmq';
import { Transform, Type } from 'class-transformer';
import { ArrayMaxSize, Equals, IsArray, IsBoolean, IsIn, IsISO8601, IsInt, IsNumber, IsOptional, IsString, IsUUID, Length, Matches, Max, MaxLength, Min } from 'class-validator';
import type { Request } from 'express';
import multer from 'multer';
import { randomUUID } from 'node:crypto';
import { mkdir, rm, stat } from 'node:fs/promises';
import { join } from 'node:path';
import { AuthUser, Me, Public } from './auth.js';
import { config } from './config.js';
import { Db, Row } from './infra.js';
import { keyedHash, mediaUrl } from './security.js';
import { Storage } from './storage.js';
import { audioFromHls, probe, transcode, writeSubtitle } from './transcode.js';

/** Cột dùng chung cho mọi danh sách video. */
export const V = `v.id,v.title,v.category,v.tags,v.kind,v.status,v.visibility,v.duration_s,v.width,v.height,v.view_count,v.like_count,
  v.published_at,v.created_at,v.error,v.allow_background,v.allow_download,v.allow_share,v.license_expires_at,c.id AS channel_id,c.name AS channel_name,c.handle AS channel_handle`;
export const LICENSED = `(v.license_expires_at IS NULL OR v.license_expires_at>now())`;
export const PUBLIC_VIDEO = `v.status='ready' AND v.visibility='public' AND ${LICENSED}`;

export function videoJson(r: Row) {
  return {
    source: 'tuber', id: r.id, title: r.title, category: r.category, tags: r.tags, kind: r.kind, status: r.status, visibility: r.visibility,
    durationS: r.duration_s, width: r.width, height: r.height, viewCount: Number(r.view_count), likeCount: Number(r.like_count),
    publishedAt: r.published_at, createdAt: r.created_at, error: r.error ?? undefined,
    channel: { id: r.channel_id, name: r.channel_name, handle: r.channel_handle },
    thumbnailUrl: r.status === 'ready' ? mediaUrl(r.id, 'thumb.jpg') : null,
    // Quyền của từng nội dung; ứng dụng không cho phát nền hay tải xuống nếu cờ tương ứng không bật.
    permissions: { background: r.allow_background === true, download: r.allow_download === true, share: r.allow_share === true && r.visibility !== 'private', expiresAt: r.license_expires_at ?? null },
    ...(r.position_s != null ? { positionS: r.position_s } : {}),
    ...(r.reason ? { reason: r.reason } : {}),
  };
}

export class PageDto {
  @ApiPropertyOptional({ default: 24 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) limit = 24;
  @ApiPropertyOptional({ default: 0 }) @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(2000) offset = 0;
}
const tagList = ({ value }: { value: unknown }) =>
  (Array.isArray(value) ? value : typeof value === 'string' ? value.split(',') : []).map((s) => String(s).trim().toLowerCase()).filter(Boolean);

const flag = ({ value }: { value: unknown }) => (value === 'true' ? true : value === 'false' ? false : value);
/** Quyền của nội dung. Bỏ trống: nội dung được cấp phép thì coi như chưa rõ nên không cho phát nền; không loại nào tự cho tải xuống. */
export class PermissionDto {
  @ApiPropertyOptional() @IsOptional() @Transform(flag) @IsBoolean() allowBackground?: boolean;
  @ApiPropertyOptional() @IsOptional() @Transform(flag) @IsBoolean() allowDownload?: boolean;
  @ApiPropertyOptional() @IsOptional() @Transform(flag) @IsBoolean() allowShare?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsISO8601() licenseExpiresAt?: string;
}
export class UploadDto extends PermissionDto {
  @ApiProperty() @IsString() @Length(1, 120) title: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(5000) description = '';
  @ApiProperty() @IsString() @MaxLength(30) category: string;
  @ApiPropertyOptional() @IsOptional() @Transform(tagList) @IsArray() @ArrayMaxSize(15) @IsString({ each: true }) @MaxLength(40, { each: true }) tags: string[] = [];
  @ApiPropertyOptional({ enum: ['public', 'unlisted', 'private'] }) @IsOptional() @IsIn(['public', 'unlisted', 'private']) visibility = 'public';
  @ApiProperty({ enum: ['own', 'licensed', 'cc', 'public_domain'] }) @IsIn(['own', 'licensed', 'cc', 'public_domain']) rightsBasis: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(1000) rightsNote = '';
  @ApiProperty({ description: 'Phải là "true"' }) @Equals('true', { message: 'Bạn cần xác nhận có quyền phát hành video này' }) rightsConfirmed: string;
}
export class EditDto extends PermissionDto {
  @ApiPropertyOptional({ enum: ['video', 'short'], description: 'Người đăng tự chọn; short chỉ nhận video dọc tối đa 3 phút' }) @IsOptional() @IsIn(['video', 'short']) kind?: 'video' | 'short';
  @ApiPropertyOptional() @IsOptional() @IsString() @Length(1, 120) title?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(5000) description?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(30) category?: string;
  @ApiPropertyOptional() @IsOptional() @Transform(tagList) @IsArray() @ArrayMaxSize(15) @MaxLength(40, { each: true }) tags?: string[];
  @ApiPropertyOptional() @IsOptional() @IsIn(['public', 'unlisted', 'private']) visibility?: string;
}
export class ProgressDto {
  @ApiProperty() @IsUUID() sessionId: string;
  @ApiProperty() @IsNumber() @Min(0) @Max(1e6) positionS: number;
  @ApiProperty() @IsNumber() @Min(0) @Max(3600) watchedDeltaS: number;
}
export class SubtitleDto {
  @ApiProperty() @IsString() @Length(1, 40) label: string;
  @ApiProperty({ description: 'Nội dung SRT hoặc WebVTT' }) @IsString() @Length(1, 500_000) text: string;
}
export class ReportDto {
  @ApiProperty({ enum: ['copyright', 'illegal', 'spam', 'other'] }) @IsIn(['copyright', 'illegal', 'spam', 'other']) reason: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(2000) detail = '';
}
class LangParam { @Matches(/^[a-z]{2,3}(-[A-Za-z0-9]{2,8})?$/) lang: string; @IsUUID() id: string; }

const conn = (() => { const u = new URL(config.redisUrl); return { host: u.hostname, port: Number(u.port || 6379), username: u.username || undefined, password: decodeURIComponent(u.password) || undefined }; })();

@Injectable()
export class VideoService implements OnApplicationBootstrap, OnModuleDestroy {
  private readonly queue = new Queue('transcode', { connection: conn });
  private worker?: Worker;
  constructor(private readonly db: Db, private readonly storage: Storage) {
    this.queue.on('error', (e) => console.error('queue', e.message));
  }

  async onApplicationBootstrap() {
    if (config.workerMode === 'api') return;
    this.worker = new Worker('transcode', async (job) => this.process(job.data.videoId, job.data.file), {
      connection: conn, concurrency: Number(process.env.TRANSCODE_CONCURRENCY ?? 1), lockDuration: 120_000,
    });
    void this.backfillAudio().catch((e) => console.error('audio', e.message));
    this.worker.on('error', (e) => console.error('worker', e.message));
    this.worker.on('failed', async (job, e) => {
      console.error('transcode', job?.data.videoId, e.message);
      if (!job || job.attemptsMade < (job.opts.attempts ?? 1)) return;
      await this.db.q(`UPDATE videos SET status='failed', error='Không xử lý được file video này' WHERE id=$1`, [job.data.videoId]);
      await rm(job.data.file, { force: true });
    });
  }
  async onModuleDestroy() { await this.worker?.close(); await this.queue.close(); }

  async upload(userId: string, file: Express.Multer.File | undefined, d: UploadDto) {
    if (!file) throw new BadRequestException('Thiếu file video');
    try {
      if (!(await this.db.one('SELECT 1 FROM categories WHERE slug=$1', [d.category]))) throw new BadRequestException('Danh mục không tồn tại');
      await probe(file.path).catch(() => { throw new BadRequestException('File không phải video hợp lệ (hỗ trợ MP4, MOV, WebM, MKV, AVI, TS)'); });
      const r = await this.db.one(
        `INSERT INTO videos(channel_id,title,description,category,tags,visibility,rights_basis,rights_note,rights_confirmed_at,allow_background,allow_download,allow_share,license_expires_at)
         SELECT id,$2,$3,$4,$5,$6,$7,$8,now(),$9,$10,$11,$12 FROM channels WHERE owner_id=$1 RETURNING id`,
        [userId, d.title.trim(), d.description, d.category, d.tags, d.visibility, d.rightsBasis, d.rightsNote, d.allowBackground ?? d.rightsBasis !== 'licensed', d.allowDownload ?? false, d.allowShare ?? true, d.licenseExpiresAt ?? null],
      );
      if (!r) throw new ForbiddenException('Tài khoản không có kênh');
      await this.queue.add('transcode', { videoId: r.id, file: file.path }, { jobId: r.id, attempts: 2, backoff: 2000, removeOnComplete: 100, removeOnFail: 100 });
      return { id: r.id, status: 'processing' };
    } catch (e) {
      await rm(file.path, { force: true });
      throw e;
    }
  }

  async process(videoId: string, file: string) {
    const out = join(this.storage.tmp, `out-${videoId}`);
    await rm(out, { recursive: true, force: true });
    await mkdir(out, { recursive: true });
    try {
      const p = await probe(file);
      const rs = await transcode(file, out, p);
      await this.storage.putDir(videoId, out);
      const kind = p.height > p.width && p.durationS <= 180 ? 'short' : 'video';
      const done = await this.db.one(
        `UPDATE videos SET status='ready',duration_s=$2,width=$3,height=$4,renditions=$5,kind=$6,audio_file=$7,error=NULL,
          published_at=CASE WHEN visibility='public' THEN coalesce(published_at,now()) END WHERE id=$1 RETURNING visibility`,
        [videoId, p.durationS, p.width, p.height, JSON.stringify(rs), kind, p.hasAudio],
      );
      if (!done) await this.storage.removeVideo(videoId); // đã bị xóa trong lúc xử lý
      else if (done.visibility === 'public') await this.notify(videoId);
      await rm(file, { force: true });
    } finally {
      await rm(out, { recursive: true, force: true });
    }
  }

  /** Video xử lý trước khi có file tiếng riêng: tạo bù lần lượt, không đụng file cũ. */
  private async backfillAudio() {
    for (const v of await this.db.q(`SELECT id,renditions FROM videos WHERE status='ready' AND audio_file IS NULL`)) {
      const dir = this.storage.localDir(v.id), r = v.renditions?.[0]?.name;
      if (!dir || !r) continue;
      try { await this.db.q('UPDATE videos SET audio_file=$2 WHERE id=$1', [v.id, await audioFromHls(dir, r)]); }
      catch (e: any) { console.warn(`Chưa tạo được file tiếng cho video ${v.id}: ${e.message}`); }
    }
  }

  private notify(videoId: string) {
    return this.db.q(
      `INSERT INTO notifications(user_id,type,video_id) SELECT s.user_id,'new_video',v.id FROM videos v JOIN subscriptions s ON s.channel_id=v.channel_id
       WHERE v.id=$1 AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.video_id=v.id AND n.user_id=s.user_id)`, [videoId]);
  }

  /** Lấy video nếu người gọi được phép xem; video riêng tư trả 404 để không lộ sự tồn tại. */
  async visible(id: string, userId?: string): Promise<Row> {
    const r = await this.db.one(`SELECT ${V},v.description,v.renditions,v.audio_file,v.rights_basis,v.rights_note,c.owner_id FROM videos v JOIN channels c ON c.id=v.channel_id WHERE v.id=$1`, [id]);
    if (!r || (r.owner_id !== userId && (r.visibility === 'private' || r.status !== 'ready' || (r.license_expires_at && r.license_expires_at < new Date())))) throw new NotFoundException('Không tìm thấy video');
    return r;
  }
  async owned(id: string, userId: string): Promise<Row> {
    const r = await this.visible(id, userId);
    if (r.owner_id !== userId) throw new ForbiddenException('Bạn không sở hữu video này');
    return r;
  }

  async detail(id: string, userId?: string) {
    const r = await this.visible(id, userId);
    const [subs, x] = await Promise.all([
      this.db.q('SELECT lang,label FROM subtitles WHERE video_id=$1 ORDER BY lang', [id]),
      this.db.one(
        `SELECT (SELECT count(*)::int FROM subscriptions WHERE channel_id=$2) AS subs,
          EXISTS(SELECT 1 FROM likes WHERE video_id=$1 AND user_id=$3) AS liked,
          EXISTS(SELECT 1 FROM subscriptions WHERE channel_id=$2 AND user_id=$3) AS subscribed,
          (SELECT position_s FROM watch_history WHERE video_id=$1 AND user_id=$3) AS pos`, [id, r.channel_id, userId ?? null]),
    ]);
    const j = videoJson(r);
    return {
      ...j, channel: { ...j.channel, subscriberCount: x!.subs, subscribed: x!.subscribed }, description: r.description, liked: x!.liked, positionS: x!.pos ?? 0,
      rightsBasis: r.rights_basis, rightsNote: r.rights_note, isOwner: r.owner_id === userId,
      playback: r.status !== 'ready' ? null : {
        hlsUrl: mediaUrl(id, 'hls/master.m3u8'),
        ...(r.audio_file && r.allow_background ? { audioUrl: mediaUrl(id, 'audio.m4a') } : {}), // chỉ cho nội dung có quyền phát nền
        renditions: r.renditions.map((q: any) => ({ ...q, url: mediaUrl(id, `hls/${q.name}/index.m3u8`) })),
        subtitles: subs.map((s) => ({ ...s, url: mediaUrl(id, `subs/${s.lang}.vtt`) })),
      },
    };
  }

  async edit(id: string, userId: string, d: EditDto) {
    const before = await this.owned(id, userId);
    if (d.category && !(await this.db.one('SELECT 1 FROM categories WHERE slug=$1', [d.category]))) throw new BadRequestException('Danh mục không tồn tại');
    if (d.kind === 'short' && !(before.height > before.width && before.duration_s <= 180)) throw new BadRequestException('Video ngắn phải là video dọc, dài tối đa 3 phút');
    await this.db.q(
      `UPDATE videos SET kind=coalesce($7,kind),allow_background=coalesce($8,allow_background),allow_download=coalesce($9,allow_download),allow_share=coalesce($10,allow_share),license_expires_at=coalesce($11,license_expires_at),title=coalesce($2,title),description=coalesce($3,description),category=coalesce($4,category),tags=coalesce($5,tags),visibility=coalesce($6,visibility),
        published_at=CASE WHEN status='ready' AND coalesce($6,visibility)='public' THEN coalesce(published_at,now()) ELSE published_at END WHERE id=$1`,
      [id, d.title?.trim() ?? null, d.description ?? null, d.category ?? null, d.tags ?? null, d.visibility ?? null, d.kind ?? null, d.allowBackground ?? null, d.allowDownload ?? null, d.allowShare ?? null, d.licenseExpiresAt ?? null]);
    if (d.visibility === 'public' && before.visibility !== 'public' && before.status === 'ready') await this.notify(id);
    return this.detail(id, userId);
  }

  async remove(id: string, userId: string) {
    await this.owned(id, userId);
    await this.db.q('DELETE FROM videos WHERE id=$1', [id]);
    await this.storage.removeVideo(id);
  }

  async subtitle(id: string, userId: string, lang: string, d: SubtitleDto) {
    await this.owned(id, userId);
    const dir = join(this.storage.tmp, `sub-${randomUUID()}`);
    try {
      await writeSubtitle(dir, lang, d.text).catch((e) => { throw new BadRequestException(e.message); });
      await this.storage.putDir(id, dir);
    } finally { await rm(dir, { recursive: true, force: true }); }
    await this.db.q('INSERT INTO subtitles VALUES ($1,$2,$3) ON CONFLICT (video_id,lang) DO UPDATE SET label=excluded.label', [id, lang, d.label]);
  }

  /** Mở phiên xem. Người đã đăng nhập tính theo tài khoản, người khác tính theo mã băm có khóa của IP. */
  async play(id: string, userId: string | undefined, ip: string) {
    await this.visible(id, userId);
    const key = userId ? `u:${userId}` : `a:${keyedHash(`viewer|${ip}`)}`;
    return { sessionId: (await this.db.one('INSERT INTO view_sessions(video_id,viewer_key) VALUES ($1,$2) RETURNING id', [id, key]))!.id };
  }

  async progress(id: string, userId: string | undefined, d: ProgressDto) {
    return this.db.tx(async (t) => {
      // Số giây được cộng không thể nhanh hơn thời gian thực (cho phép xem 2x).
      const [s] = await t.q(
        `UPDATE view_sessions SET watched_s=watched_s+least($3::float8, 2*extract(epoch FROM now()-last_seen_at)+1), last_seen_at=now()
         WHERE id=$1 AND video_id=$2 RETURNING watched_s,viewer_key,counted_at`, [d.sessionId, id, d.watchedDeltaS]);
      if (!s) throw new NotFoundException('Phiên xem không tồn tại');
      const [v] = await t.q('SELECT duration_s FROM videos WHERE id=$1', [id]);
      let counted = false;
      if (!s.counted_at && s.watched_s >= Math.min(30, v.duration_s * 0.5)) {
        await t.q('SELECT pg_advisory_xact_lock(hashtextextended($1,0))', [`${id}|${s.viewer_key}`]);
        const [dup] = await t.q(`SELECT 1 FROM view_sessions WHERE video_id=$1 AND viewer_key=$2 AND counted_at>now()-interval '6 hours'`, [id, s.viewer_key]);
        if (!dup) {
          await t.q('UPDATE view_sessions SET counted_at=now() WHERE id=$1', [d.sessionId]);
          await t.q('UPDATE videos SET view_count=view_count+1 WHERE id=$1', [id]);
          counted = true;
        }
      }
      if (userId && s.viewer_key === `u:${userId}`) {
        await t.q(
          `INSERT INTO watch_history(user_id,video_id,position_s,watched_s) SELECT $1,$2,least($3,$5::float8),least($4,$5::float8) FROM users WHERE id=$1 AND save_history
           ON CONFLICT (user_id,video_id) DO UPDATE SET position_s=excluded.position_s, watched_s=greatest(watch_history.watched_s,excluded.watched_s), updated_at=now()`,
          [userId, id, d.positionS, s.watched_s, v.duration_s]);
      }
      return { counted };
    });
  }

  async report(id: string, userId: string | undefined, d: ReportDto) {
    await this.visible(id, userId);
    await this.db.q('INSERT INTO reports(video_id,reporter_id,reason,detail) VALUES ($1,$2,$3,$4)', [id, userId ?? null, d.reason, d.detail]);
  }
}

const upload = FileInterceptor('file', {
  storage: multer.diskStorage({ destination: join(config.dataDir, 'tmp'), filename: (_r, _f, cb) => cb(null, `up-${randomUUID()}`) }),
  limits: { fileSize: config.maxUploadBytes, files: 1, fields: 20, fieldSize: 64 * 1024 },
});

@ApiTags('Video')
@Controller('videos')
export class VideoController {
  constructor(private readonly s: VideoService) {}
  @ApiBearerAuth() @ApiConsumes('multipart/form-data') @Throttle({ default: { limit: 20 * config.rateLimitScale, ttl: 3_600_000 } })
  @UseInterceptors(upload) @Post()
  async upload(@Me() u: AuthUser, @UploadedFile() f: Express.Multer.File, @Body() d: UploadDto) { return this.s.upload(u.id, f, d); }
  @Public() @Get(':id') detail(@Param('id', ParseUUIDPipe) id: string, @Me() u?: AuthUser) { return this.s.detail(id, u?.id); }
  @ApiBearerAuth() @Patch(':id') edit(@Param('id', ParseUUIDPipe) id: string, @Me() u: AuthUser, @Body() d: EditDto) { return this.s.edit(id, u.id, d); }
  @ApiBearerAuth() @HttpCode(204) @Delete(':id') remove(@Param('id', ParseUUIDPipe) id: string, @Me() u: AuthUser) { return this.s.remove(id, u.id); }
  @ApiBearerAuth() @HttpCode(204) @Put(':id/subtitles/:lang') sub(@Param() p: LangParam, @Me() u: AuthUser, @Body() d: SubtitleDto) { return this.s.subtitle(p.id, u.id, p.lang, d); }
  @Public() @Post(':id/play') play(@Param('id', ParseUUIDPipe) id: string, @Req() r: Request, @Me() u?: AuthUser) { return this.s.play(id, u?.id, r.ip ?? ''); }
  @Public() @HttpCode(200) @Post(':id/progress') progress(@Param('id', ParseUUIDPipe) id: string, @Body() d: ProgressDto, @Me() u?: AuthUser) { return this.s.progress(id, u?.id, d); }
  @Public() @Throttle({ default: { limit: 10 * config.rateLimitScale, ttl: 3_600_000 } }) @HttpCode(204) @Post(':id/report')
  report(@Param('id', ParseUUIDPipe) id: string, @Body() d: ReportDto, @Me() u?: AuthUser) { return this.s.report(id, u?.id, d); }
}

@Module({ controllers: [VideoController], providers: [VideoService], exports: [VideoService] })
export class VideoModule {}
