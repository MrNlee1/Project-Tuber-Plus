import { Controller, Get, HttpCode, Injectable, Module, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { IsIn, IsOptional, IsString, Length, MaxLength } from 'class-validator';
import { AuthUser, Me, Public } from './auth.js';
import { Db } from './infra.js';
import { PageDto, PUBLIC_VIDEO, V, VideoModule, videoJson, VideoService } from './videos.js';

export class FeedDto extends PageDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(30) category?: string;
  @ApiPropertyOptional({ enum: ['video', 'short'] }) @IsOptional() @IsIn(['video', 'short']) kind: 'video' | 'short' = 'video';
}
export class SearchDto extends PageDto {
  @ApiProperty() @IsString() @Length(1, 120) q: string;
  @ApiPropertyOptional({ enum: ['relevance', 'newest', 'views'] }) @IsOptional() @IsIn(['relevance', 'newest', 'views']) sort = 'relevance';
  @ApiPropertyOptional({ enum: ['short', 'medium', 'long'] }) @IsOptional() @IsIn(['short', 'medium', 'long']) duration?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(30) category?: string;
  @ApiPropertyOptional({ enum: ['video', 'short'], description: 'Bỏ trống: mọi loại' }) @IsOptional() @IsIn(['video', 'short']) kind?: 'video' | 'short';
}

/** "Hà Nội 2024!" -> ["ha","noi","2024"] */
export function searchTokens(q: string): string[] {
  return q.normalize('NFD').replace(/\p{M}/gu, '').replace(/[đĐ]/g, 'd').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean).slice(0, 10);
}

const FRESH = `exp(-extract(epoch FROM now()-v.published_at)/86400/14)`;
const POP = `least(1, ln(1+v.view_count)/12)`;

@Injectable()
export class FeedService {
  constructor(private readonly db: Db, private readonly videos: VideoService) {}

  async feed(userId: string | undefined, d: FeedDto) {
    const u = userId ? await this.db.one('SELECT personalization FROM users WHERE id=$1', [userId]) : undefined;
    const rows = u?.personalization ? await this.personal(userId!, d) : await this.db.q(
      `SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id WHERE ${PUBLIC_VIDEO} AND v.kind=$1 AND ($2::text IS NULL OR v.category=$2)
       ORDER BY 0.6*${FRESH}+0.4*${POP} DESC, v.id LIMIT $3 OFFSET $4`, [d.kind, d.category ?? null, d.limit, d.offset]);
    return { personalized: !!u?.personalization, items: rows.map(videoJson) };
  }

  /** Công thức mô tả trong docs/02-KIEN-TRUC.md mục 6. Hồ sơ sở thích tính tại chỗ, không lưu. */
  private personal(userId: string, d: FeedDto) {
    return this.db.q(
      // MATERIALIZED là bắt buộc: nếu không, PostgreSQL chép tag vào truy vấn con và tính lại cho từng video.
      `WITH me AS (SELECT coalesce(reco_reset_at,'-infinity') AS since FROM users WHERE id=$1),
       sig AS (
         SELECT h.video_id, least(1, h.watched_s/greatest(v.duration_s,1)) AS w FROM watch_history h JOIN videos v ON v.id=h.video_id, me WHERE h.user_id=$1 AND h.updated_at>me.since
         UNION ALL SELECT l.video_id, 1 FROM likes l, me WHERE l.user_id=$1 AND l.created_at>me.since),
       cat AS MATERIALIZED (SELECT category, least(1, sum(w)/greatest(max(sum(w)) OVER (), 1)) AS w FROM (
           SELECT v.category, s.w FROM sig s JOIN videos v ON v.id=s.video_id
           UNION ALL SELECT category, 3 FROM interests WHERE user_id=$1) x GROUP BY category),
       tag AS MATERIALIZED (SELECT t, sum(s.w) AS w FROM sig s JOIN videos v ON v.id=s.video_id, unnest(v.tags) t GROUP BY t),
       cand AS (
         SELECT ${V}, coalesce(cat.w,0) AS cw, (sub.user_id IS NOT NULL)::int AS sw,
           least(1, coalesce((SELECT sum(tag.w) FROM tag WHERE tag.t=ANY(v.tags)),0)/3) AS tw, ${FRESH} AS fw, ${POP} AS pw,
           CASE WHEN h.watched_s>=0.8*v.duration_s THEN 0.5 ELSE 0 END AS seen
         FROM videos v JOIN channels c ON c.id=v.channel_id LEFT JOIN cat ON cat.category=v.category
         LEFT JOIN subscriptions sub ON sub.channel_id=v.channel_id AND sub.user_id=$1
         LEFT JOIN watch_history h ON h.video_id=v.id AND h.user_id=$1
         WHERE ${PUBLIC_VIDEO} AND v.kind=$2 AND ($3::text IS NULL OR v.category=$3))
       SELECT *, CASE WHEN sw=1 THEN 'subscribed' WHEN tw>=0.5 THEN 'topic' WHEN cw>=0.5 THEN 'category' END AS reason
       FROM cand ORDER BY 0.30*cw+0.25*sw+0.20*tw+0.15*fw+0.10*pw-seen DESC, id LIMIT $4 OFFSET $5`,
      [userId, d.kind, d.category ?? null, d.limit, d.offset]);
  }

  async related(id: string, userId: string | undefined, limit: number) {
    await this.videos.visible(id, userId);
    const rows = await this.db.q(
      `SELECT ${V}, CASE WHEN v.channel_id=o.channel_id OR v.tags && o.tags OR (v.category=o.category AND o.category<>'other') THEN 'related' END AS reason
       FROM videos v JOIN channels c ON c.id=v.channel_id, (SELECT category,channel_id,tags,kind FROM videos WHERE id=$1) o
       WHERE ${PUBLIC_VIDEO} AND v.kind=o.kind AND v.id<>$1
       ORDER BY 0.35*(v.category=o.category)::int+0.15*(v.channel_id=o.channel_id)::int
         +0.30*least(1,(SELECT count(*) FROM unnest(v.tags) t WHERE t=ANY(o.tags))/3.0)+0.10*${FRESH}+0.10*${POP} DESC, v.id LIMIT $2`, [id, limit]);
    return { items: rows.map(videoJson) };
  }

  async search(d: SearchDto) {
    const tokens = searchTokens(d.q);
    if (!tokens.length) return { items: [], channels: [] };
    const plain = tokens.join(' ');
    const tsq = tokens.map((t) => `${t}:*`).join(' & ');
    const dur = { short: 'v.duration_s<240', medium: 'v.duration_s BETWEEN 240 AND 1200', long: 'v.duration_s>1200' }[d.duration ?? ''] ?? 'true';
    const order = { newest: 'v.published_at DESC', views: 'v.view_count DESC' }[d.sort] ??
      `(v.search @@ q) DESC, ts_rank(v.search,q)+0.5*word_similarity($2,v.search_text)+0.05*${POP} DESC`;
    const [rows, channels] = await Promise.all([
      this.db.q(
        `SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id, to_tsquery('simple',$1) q
         WHERE ${PUBLIC_VIDEO} AND (v.search @@ q OR $2 <% v.search_text) AND ${dur} AND ($3::text IS NULL OR v.category=$3) AND ($6::text IS NULL OR v.kind=$6)
         ORDER BY ${order}, v.id LIMIT $4 OFFSET $5`, [tsq, plain, d.category ?? null, d.limit, d.offset, d.kind ?? null]),
      d.offset || d.kind === 'short' ? [] : this.db.q(
        `SELECT id,name,handle,(SELECT count(*)::int FROM subscriptions s WHERE s.channel_id=c.id) AS "subscriberCount" FROM channels c
         WHERE lower(unaccent(name)) LIKE '%'||$1||'%' AND EXISTS (SELECT 1 FROM videos v WHERE v.channel_id=c.id AND ${PUBLIC_VIDEO}) ORDER BY 4 DESC LIMIT 5`, [plain]),
    ]);
    return { items: rows.map(videoJson), channels };
  }
}

@ApiTags('Khám phá')
@Controller()
export class FeedController {
  constructor(private readonly s: FeedService, private readonly db: Db) {}
  @Public() @Get('categories') async categories() { return { items: await this.db.q('SELECT slug,name FROM categories ORDER BY sort') }; }
  @Public() @Get('feed') feed(@Query() d: FeedDto, @Me() u?: AuthUser) { return this.s.feed(u?.id, d); }
  @Public() @Get('search') search(@Query() d: SearchDto) { return this.s.search(d); }
  @Public() @Get('videos/:id/related') related(@Param('id', ParseUUIDPipe) id: string, @Query() d: PageDto, @Me() u?: AuthUser) { return this.s.related(id, u?.id, d.limit); }
  @ApiBearerAuth() @HttpCode(204) @Post('me/recommendations/reset') async reset(@Me() u: AuthUser) {
    await this.db.tx(async (t) => {
      await t.q('UPDATE users SET reco_reset_at=now() WHERE id=$1', [u.id]);
      await t.q('DELETE FROM interests WHERE user_id=$1', [u.id]);
    });
  }
}

@Module({ imports: [VideoModule], controllers: [FeedController], providers: [FeedService] })
export class FeedModule {}
