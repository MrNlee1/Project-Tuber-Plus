import { BadGatewayException, Controller, Get, HttpException, Injectable, Module, Query, ServiceUnavailableException } from '@nestjs/common';
import { ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { IsIn, IsOptional, IsString, Length, Matches } from 'class-validator';
import { Public } from './auth.js';
import { config } from './config.js';
import { searchTokens } from './feed.js';
import { Cache } from './infra.js';
import { sha256 } from './security.js';

export class YtSearchDto {
  @ApiProperty() @IsString() @Length(1, 120) q: string;
  @ApiPropertyOptional({ enum: ['video', 'channel'] }) @IsOptional() @IsIn(['video', 'channel']) type: 'video' | 'channel' = 'video';
  @ApiPropertyOptional() @IsOptional() @Matches(/^[\w-]{1,100}$/) pageToken?: string;
  @ApiPropertyOptional({ enum: ['relevance', 'newest', 'views'] }) @IsOptional() @IsIn(['relevance', 'newest', 'views']) sort: 'relevance' | 'newest' | 'views' = 'relevance';
  @ApiPropertyOptional({ enum: ['short', 'medium', 'long'] }) @IsOptional() @IsIn(['short', 'medium', 'long']) duration?: 'short' | 'medium' | 'long';
  @ApiPropertyOptional({ enum: ['short', 'music'], description: 'short: chỉ video YouTube xếp là Shorts; music: danh mục Âm nhạc' }) @IsOptional() @IsIn(['short', 'music']) kind?: 'short' | 'music';
}
export class YtPopularDto {
  @ApiPropertyOptional({ enum: ['short'], description: 'Chỉ lấy video YouTube xếp là Shorts' }) @IsOptional() @IsIn(['short']) kind?: 'short';
  @ApiPropertyOptional() @IsOptional() @Matches(/^[a-z]{1,30}$/) category?: string;
  @ApiPropertyOptional() @IsOptional() @Matches(/^[\w-]{1,100}$/) pageToken?: string;
}

export class YtRelatedDto {
  @ApiPropertyOptional({ enum: ['video'], description: 'Chỉ lấy video thường, không có video ngắn' }) @IsOptional() @IsIn(['video']) kind?: 'video';
  @ApiProperty() @Matches(/^[\w-]{11}$/) id: string;
}

/** Danh mục của ứng dụng -> videoCategoryId của YouTube. Danh mục không có trong bảng thì không có mục YouTube. */
const YT_CATEGORY: Record<string, string> = { music: '10', tech: '28', education: '27', entertainment: '24', gaming: '20', sports: '17', travel: '19', film: '1', news: '25', life: '26' };

/** Chỉ nhận video công khai, xử lý xong, cho nhúng, không giới hạn tuổi, không chặn ở vùng của người xem, không phải buổi phát chưa bắt đầu. */
export function playableHere(i: any, region: string): boolean {
  const r = i.contentDetails?.regionRestriction;
  return i.status?.embeddable === true && (i.status.privacyStatus ?? 'public') === 'public' && (i.status.uploadStatus ?? 'processed') === 'processed'
    && i.contentDetails?.contentRating?.ytRating !== 'ytAgeRestricted' && i.snippet?.liveBroadcastContent !== 'upcoming'
    && !r?.blocked?.includes(region) && (!r?.allowed || r.allowed.includes(region));
}
/** Điều kiện cần (dọc, tối đa 3 phút), chỉ để chọn ứng viên. Có phải Shorts hay không do YoutubeService.onlyShorts hỏi YouTube. */
export function isVerticalShort(i: any): boolean {
  const s = isoDuration(i.contentDetails?.duration ?? '');
  return s > 0 && s <= 180 && Number(i.player?.embedHeight) > Number(i.player?.embedWidth);
}
/** Có thể là video ngắn: dọc, vuông hoặc tự ghi #shorts. Dùng để loại khỏi danh sách video thường, nên rộng hơn isVerticalShort. */
export function looksShort(i: any): boolean {
  const s = isoDuration(i.contentDetails?.duration ?? ''), h = Number(i.player?.embedHeight), w = Number(i.player?.embedWidth);
  return s > 0 && s <= 180 && (h >= w || /#\s?shorts?\b/i.test(i.snippet?.title ?? ''));
}
// Từ quá phổ biến trong tiêu đề, trùng nhau cũng không có nghĩa là cùng chủ đề.
const COMMON = new Set('video videos official mv full hd 4k short shorts viral trending xuhuong youtube the a an of and to in is for on with va la cua cho trong voi khi nay mot nhung cac co khong duoc den tu o ra di lai hay nhat moi new tap phan ep vs ft feat 2024 2025 2026 2027'.split(' '));
const words = (s: string) => s.split(/\s+/).reduce<string[]>((o, w) => o.concat(searchTokens(w)), []).filter((w) => w.length > 1 && !COMMON.has(w));

/**
 * Xếp video liên quan với `src`: trùng từ trong tiêu đề và thẻ (từ càng hiếm càng nặng), cùng kênh, cùng danh mục.
 * Chỉ giữ video cùng kênh, hoặc trùng ít nhất hai từ có nghĩa; cùng danh mục thôi thì chưa đủ. API chính thức không còn danh sách "video liên quan".
 */
export function rankRelated(src: any, pool: any[], short = isVerticalShort(src)): any[] {
  const bag = (i: any) => new Set([...words(i.snippet.title), ...(i.snippet.tags ?? []).slice(0, 15).flatMap(words)]);
  const key = (i: any) => searchTokens(i.snippet.title).join(' ') || i.id;
  const want = bag(src), seen = new Set([src.id, key(src)]), df = new Map<string, number>();
  const cands = pool.filter((i) => { const k = key(i); if ((short ? !isVerticalShort(i) : looksShort(i)) || seen.has(i.id) || seen.has(k)) return false; seen.add(i.id); seen.add(k); return true; }).map((i) => ({ i, bag: bag(i) }));
  for (const c of cands) for (const w of c.bag) df.set(w, (df.get(w) ?? 0) + 1);
  const idf = (w: string) => Math.log(1 + (cands.length + 1) / (df.get(w) ?? 1));
  const total = [...want].reduce((n, w) => n + idf(w), 0) || 1;
  return cands.map(({ i, bag: b }) => {
    const shared = [...want].filter((w) => b.has(w)), same = i.snippet.channelId === src.snippet.channelId;
    const text = shared.reduce((n, w) => n + idf(w), 0) / total;
    return { i, ok: same || (shared.length >= 2 && text >= 0.15), score: 0.6 * text + (same ? 0.3 : 0) + (i.snippet.categoryId === src.snippet.categoryId ? 0.1 : 0) };
  }).filter((x) => x.ok).sort((a, b) => b.score - a.score).map((x) => x.i);
}
const toVideo = (i: any, short?: unknown) => ({
  source: 'youtube', kind: short === true ? 'short' : 'video', id: i.id, title: i.snippet.title, channel: { id: i.snippet.channelId, name: i.snippet.channelTitle },
  thumbnailUrl: i.snippet.thumbnails?.medium?.url ?? null, publishedAt: i.snippet.publishedAt, durationS: isoDuration(i.contentDetails?.duration ?? '') || null,
  viewCount: i.statistics?.viewCount != null ? Number(i.statistics.viewCount) : null, url: `https://www.youtube.com/watch?v=${i.id}`, permissions: PERMISSIONS,
});
const PERMISSIONS = { background: false, download: false, share: true, expiresAt: null }; // YouTube: không phát nền, không tải xuống
const PARTS = 'snippet,contentDetails,statistics,status';

/** ISO 8601 duration -> giây */
export function isoDuration(s: string): number {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec(s);
  return m ? Number(m[1] ?? 0) * 86400 + Number(m[2] ?? 0) * 3600 + Number(m[3] ?? 0) * 60 + Number(m[4] ?? 0) : 0;
}

/**
 * Chỉ đọc siêu dữ liệu qua YouTube Data API v3 chính thức.
 * Không có và không được thêm: URL luồng phát, tải xuống, chặn quảng cáo, phát nền.
 */
@Injectable()
export class YoutubeService {
  constructor(private readonly cache: Cache) {}

  private async call(path: string, params: Record<string, string>) {
    if (!config.youtubeApiKey) throw new ServiceUnavailableException('Chưa cấu hình khóa YouTube Data API');
    let r: Response;
    try {
      r = await fetch(`${config.youtubeApiBase}/${path}?${new URLSearchParams(params)}`, { headers: { 'x-goog-api-key': config.youtubeApiKey }, signal: AbortSignal.timeout(8000) });
    } catch { throw new BadGatewayException('Không kết nối được YouTube'); }
    if (r.status === 403 || r.status === 429) throw new HttpException('YouTube tạm từ chối yêu cầu (có thể đã hết hạn mức trong ngày)', 503);
    if (r.status === 404) return { items: [] };
    if (!r.ok) throw new BadGatewayException('YouTube trả về lỗi');
    return r.json() as Promise<any>;
  }

  /** Chính sách cho phép giữ tối đa 30 ngày; giữ 6 giờ. */
  private async cached<T>(parts: unknown[], load: () => Promise<T>): Promise<T> {
    const key = `yt3:${sha256(JSON.stringify(parts))}`, hit = await this.cache.redis.get(key).catch(() => null);
    if (hit) return JSON.parse(hit);
    const out = await load();
    await this.cache.redis.set(key, JSON.stringify(out), 'EX', 6 * 3600).catch(() => null);
    return out;
  }

  /**
   * Shorts theo chính YouTube: mỗi kênh có playlist Shorts riêng (UUSH…), hỏi xem video có trong đó không.
   * Mỗi video 1 đơn vị, nhớ 25 ngày. Không hỏi được thì coi là chưa xác định và không gắn nhãn Shorts.
   */
  private async onlyShorts(items: any[], maybe = isVerticalShort): Promise<{ shorts: any[]; unverified: number }> {
    let unverified = 0;
    const verdict = await Promise.all(items.filter(maybe).map(async (i) => {
      const key = `ytshort:${i.id}`, hit = await this.cache.redis.get(key).catch(() => null);
      if (hit) return hit === '1' ? i : null;
      try {
        const r = await this.call('playlistItems', { part: 'contentDetails', playlistId: `UUSH${i.snippet.channelId.slice(2)}`, videoId: i.id, maxResults: '1' });
        const yes = r.items.some((x: any) => x.contentDetails.videoId === i.id);
        await this.cache.redis.set(key, yes ? '1' : '0', 'EX', 25 * 86400).catch(() => null);
        return yes ? i : null;
      } catch { unverified++; return null; }
    }));
    return { shorts: verdict.filter(Boolean), unverified };
  }

  /** Siêu dữ liệu của các video còn xem được ở đây; 1 đơn vị cho 50 video. */
  async meta(ids: string[]): Promise<any[]> {
    const out: any[] = [];
    for (let i = 0; i < ids.length; i += 50) {
      const v = await this.call('videos', { part: `${PARTS},player`, id: ids.slice(i, i + 50).join(','), maxHeight: '720' }), ok = v.items.filter((x: any) => playableHere(x, config.youtubeRegion));
      const s = new Set((await this.onlyShorts(ok)).shorts);
      out.push(...ok.map((x: any) => toVideo(x, s.has(x))));
    }
    return out;
  }

  /** Danh sách phổ biến theo vùng. Dùng videos.list nên không tốn hạn mức tìm kiếm. */
  async popular(d: YtPopularDto) {
    const short = d.kind === 'short';
    // Bảng phổ biến chung không có video dọc; mục Giải trí thì gần như toàn video dọc.
    const cat = d.category ? YT_CATEGORY[d.category] : short ? YT_CATEGORY.entertainment : undefined;
    if (!config.youtubeApiKey || (d.category && !cat)) return { enabled: !!config.youtubeApiKey, items: [], nextPageToken: null };
    return this.cached(['popular', config.youtubeRegion, cat, d.pageToken, d.kind], async () => {
      const v = await this.call('videos', { part: short ? `${PARTS},player` : PARTS, chart: 'mostPopular', regionCode: config.youtubeRegion, hl: 'vi', maxResults: short ? '50' : '24', ...(short ? { maxHeight: '720' } : {}), ...(cat ? { videoCategoryId: cat } : {}), ...(d.pageToken ? { pageToken: d.pageToken } : {}) });
      const ok = v.items.filter((i: any) => playableHere(i, config.youtubeRegion)), s = short ? await this.onlyShorts(ok) : null;
      return { enabled: true, items: (s?.shorts ?? ok).map((i: any) => toVideo(i, short)), nextPageToken: v.nextPageToken ?? null, ...(s ? { unverified: s.unverified } : {}) };
    });
  }

  /** Video liên quan: video mới của cùng kênh và bảng phổ biến cùng danh mục. Tốn 4 đơn vị, không dùng lượt tìm. */
  async related(id: string, kind?: 'video') {
    if (!config.youtubeApiKey) return { enabled: false, items: [] };
    return this.cached(['related2', config.youtubeRegion, id, kind], async () => {
      const part = `${PARTS},player`, size = { maxHeight: '720', hl: 'vi' };
      const src = (await this.call('videos', { part, id, ...size })).items[0];
      if (!src) return { enabled: true, items: [] };
      const short = kind !== 'video' && isVerticalShort(src);
      const [mine, chart] = await Promise.all([
        this.call('playlistItems', { part: 'contentDetails', playlistId: `UU${src.snippet.channelId.slice(2)}`, maxResults: '50' }),
        this.call('videos', { part, chart: 'mostPopular', regionCode: config.youtubeRegion, videoCategoryId: src.snippet.categoryId ?? '24', maxResults: '50', ...size }).catch(() => ({ items: [] })),
      ]);
      const ids = mine.items.map((x: any) => x.contentDetails.videoId);
      const same = ids.length ? (await this.call('videos', { part, id: ids.join(','), ...size })).items : [];
      const ranked = rankRelated(src, [...same, ...chart.items].filter((i: any) => playableHere(i, config.youtubeRegion)), short).slice(0, 20);
      // Video từ 3 phút trở xuống có thể là video ngắn quay ngang: hỏi chính YouTube rồi bỏ ra. Không hỏi được thì giữ.
      const shorts = (await this.onlyShorts(ranked, short ? isVerticalShort : (i) => { const s = isoDuration(i.contentDetails?.duration ?? ''); return s > 0 && s <= 180; })).shorts;
      return { enabled: true, items: (short ? shorts : ranked.filter((i) => !shorts.includes(i))).map((i: any) => toVideo(i, short)) };
    });
  }

  search(d: YtSearchDto) { return this.cached([d.type, d.q.trim().toLowerCase(), d.pageToken, d.sort, d.duration, d.kind, config.youtubeRegion], () => this.runSearch(d)); }

  private async runSearch(d: YtSearchDto) {
    const s = await this.call('search', { part: 'snippet', type: d.type, q: d.q, maxResults: d.kind === 'short' ? '50' : '20', safeSearch: 'moderate', regionCode: config.youtubeRegion, ...(d.type === 'video' ? { videoEmbeddable: 'true', videoSyndicated: 'true', order: { relevance: 'relevance', newest: 'date', views: 'viewCount' }[d.sort], ...(d.kind === 'short' ? { videoDuration: 'short' } : d.duration ? { videoDuration: d.duration } : {}), ...(d.kind === 'music' ? { videoCategoryId: YT_CATEGORY.music } : {}) } : {}), ...(d.pageToken ? { pageToken: d.pageToken } : {}) });
    let items: any[], unverified: number | undefined;
    if (d.type === 'channel') {
      items = s.items.map((i: any) => ({ source: 'youtube', kind: 'channel', id: i.id.channelId, title: i.snippet.title, thumbnailUrl: i.snippet.thumbnails?.medium?.url ?? null, url: `https://www.youtube.com/channel/${i.id.channelId}` }));
    } else {
      const ids = s.items.map((i: any) => i.id.videoId).filter(Boolean);
      const v = ids.length ? await this.call('videos', { part: d.kind === 'short' ? `${PARTS},player` : PARTS, id: ids.join(','), ...(d.kind === 'short' ? { maxHeight: '720' } : {}) }) : { items: [] };
      const ok = v.items.filter((i: any) => playableHere(i, config.youtubeRegion)), sh = d.kind === 'short' ? await this.onlyShorts(ok) : null;
      items = (sh?.shorts ?? ok).map((i: any) => toVideo(i, d.kind === 'short'));
      unverified = sh?.unverified;
    }
    return { items, nextPageToken: s.nextPageToken ?? null, ...(unverified != null ? { unverified } : {}) };
  }
}

@ApiTags('YouTube (khám phá)')
@Controller('youtube')
export class YoutubeController {
  constructor(private readonly s: YoutubeService) {}
  @Public() @Get('status') status() { return { enabled: !!config.youtubeApiKey }; }
  @Public() @Throttle({ default: { limit: 60 * config.rateLimitScale, ttl: 60_000 } }) @Get('popular') popular(@Query() d: YtPopularDto) { return this.s.popular(d); }
  @Public() @Throttle({ default: { limit: 60 * config.rateLimitScale, ttl: 60_000 } }) @Get('related') related(@Query() d: YtRelatedDto) { return this.s.related(d.id, d.kind); }
  @Public() @Throttle({ default: { limit: 20 * config.rateLimitScale, ttl: 60_000 } }) @Get('search') search(@Query() d: YtSearchDto) { return this.s.search(d); }
}

@Module({ controllers: [YoutubeController], providers: [YoutubeService], exports: [YoutubeService] })
export class YoutubeModule {}
