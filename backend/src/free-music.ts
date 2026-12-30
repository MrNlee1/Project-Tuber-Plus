import { BadGatewayException, Controller, Get, Injectable, Module, NotFoundException, Param, Query, Res } from '@nestjs/common';
import { ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Type } from 'class-transformer';
import { IsIn, IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { Public } from './auth.js';
import type { Response } from 'express';
import { config } from './config.js';
import { searchTokens } from './feed.js';
import { Cache } from './infra.js';
import { sha256 } from './security.js';

/** Thể loại của ứng dụng -> chủ đề trên Internet Archive. */
export const GENRES: Record<string, string> = {
  ambient: 'ambient', electronic: 'electronic', acoustic: 'acoustic', piano: 'piano', jazz: 'jazz', classical: 'classical', rock: 'rock', folk: 'folk', hiphop: '"hip hop" OR "hip-hop" OR hiphop', chill: 'chillout OR chill OR downtempo',
};
/** Chỉ hai bộ do người quản lý duyệt, nghệ sĩ tự phát hành bằng giấy phép Creative Commons. Không lấy mục người dùng bất kỳ tải lên, vì giấy phép ghi ở đó không đáng tin. */
const COLLECTIONS = ['netlabels', 'freemusicarchive'];
const PAGE = 24, ID = /^[\w.-]{1,100}$/;

export class FreeMusicDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) q = '';
  @ApiPropertyOptional({ enum: Object.keys(GENRES) }) @IsOptional() @IsIn(Object.keys(GENRES)) genre?: string;
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) page = 1;
}

/** Câu truy vấn; từ người dùng chỉ còn chữ và số nên không chèn được cú pháp. */
export function albumQuery(q: string, genre?: string): string {
  const words = searchTokens(q).join(' ');
  return ['mediatype:audio', `collection:(${COLLECTIONS.join(' OR ')})`, 'licenseurl:*creativecommons.org*',
    ...(words ? [`(title:(${words})^5 OR creator:(${words})^5 OR subject:(${words}))`] : []), ...(genre ? [`subject:(${GENRES[genre]})`] : [])].join(' AND ');
}
/** Tên giấy phép Creative Commons, null nếu địa chỉ không phải của Creative Commons. */
export function licenseName(url: unknown): string | null {
  const m = /^https?:\/\/(?:www\.)?creativecommons\.org\/(licenses|publicdomain)\/([a-z-]+)(?:\/([\d.]+))?/i.exec(String(url ?? ''));
  if (!m) return null;
  if (m[1].toLowerCase() === 'publicdomain') return m[2].toLowerCase() === 'zero' ? 'CC0' : 'Phạm vi công cộng';
  return `CC ${m[2].toUpperCase()}${m[3] ? ` ${m[3]}` : ''}`;
}
const one = (x: unknown) => String((Array.isArray(x) ? x[0] : x) ?? '').trim();
const file = (id: string, name: string) => `https://archive.org/download/${encodeURIComponent(id)}/${name.split('/').map(encodeURIComponent).join('/')}`;
const seconds = (s: unknown) => { const p = one(s).split(':').map(Number); return p.some(Number.isNaN) || !one(s) ? null : p.reduce((a, b) => a * 60 + b, 0) || null; };
const PERMISSIONS = { background: true, download: false, share: false, expiresAt: null };

export function albumOf(d: any) {
  return { id: d.identifier, title: one(d.title) || d.identifier, artist: one(d.creator) || 'Nhiều nghệ sĩ', coverUrl: `${config.publicBaseUrl}/free-music/${encodeURIComponent(d.identifier)}/cover`, license: licenseName(one(d.licenseurl)), licenseUrl: one(d.licenseurl), pageUrl: `https://archive.org/details/${encodeURIComponent(d.identifier)}` };
}
/** Mỗi bài một file MP3: bản gốc nếu là MP3, không thì bản MP3 chất lượng tốt nhất được tạo từ bản gốc. */
export function tracksOf(m: any) {
  const album = albumOf(m.metadata), best = new Map<string, any>();
  const rank = (f: any) => (/^64kbps/i.test(f.format) ? 0 : f.source === 'original' ? 2 : 1);
  for (const f of m.files ?? []) {
    if (!/mp3$/i.test(f.format ?? '') || !/\.mp3$/i.test(f.name) || f.private === 'true') continue;
    const key = f.source === 'original' ? f.name : one(f.original) || f.name, old = best.get(key);
    if (!old || rank(f) > rank(old)) best.set(key, f);
  }
  const no = (f: any) => parseInt(one(f.track), 10) || 9999;
  return [...best.values()].sort((a, b) => no(a) - no(b) || a.name.localeCompare(b.name, 'en', { numeric: true })).slice(0, 200).map((f) => ({
    source: 'free', kind: 'audio', id: `${album.id}/${f.name}`, title: one(f.title) || f.name.replace(/^.*\/|\.mp3$/gi, '').replaceAll('_', ' '), channel: { id: '', name: one(f.artist) || one(f.creator) || album.artist },
    thumbnailUrl: album.coverUrl, durationS: seconds(f.length), url: file(album.id, f.name), permissions: PERMISSIONS, album: { id: album.id, title: album.title, license: album.license, pageUrl: album.pageUrl },
  }));
}

/** Nhạc tự do từ Internet Archive. Máy chủ chỉ đọc danh mục; điện thoại phát thẳng file công khai của họ. */
@Injectable()
export class FreeMusicService {
  constructor(private readonly cache: Cache) {}
  private async get(url: string): Promise<any> {
    const key = `ia1:${sha256(url)}`, hit = await this.cache.redis.get(key).catch(() => null);
    if (hit) return JSON.parse(hit);
    let j: any;
    try {
      const r = await fetch(url, { headers: { 'user-agent': 'music-client/1.0' }, signal: AbortSignal.timeout(12_000) });
      if (!r.ok) throw new Error(String(r.status));
      j = await r.json();
    } catch { throw new BadGatewayException('Không kết nối được kho nhạc tự do. Hãy thử lại sau.'); }
    if (j.error) throw new BadGatewayException('Kho nhạc tự do trả về lỗi');
    await this.cache.redis.set(key, JSON.stringify(j), 'EX', 86_400).catch(() => null);
    return j;
  }
  /** Ảnh bìa: kho gốc trả chậm và hay từ chối, nên nhớ lại 7 ngày. null: album không có bìa. */
  async cover(id: string): Promise<{ type: string; body: Buffer } | null> {
    if (!ID.test(id)) return null;
    const key = `iacover1:${id}`, hit = await this.cache.redis.get(key).catch(() => null);
    if (hit != null) { const i = hit.indexOf(','); return i < 0 ? null : { type: hit.slice(0, i), body: Buffer.from(hit.slice(i + 1), 'base64') }; }
    const r = await fetch(`${config.archiveBase}/services/img/${id}`, { headers: { 'user-agent': 'music-client/1.0' }, signal: AbortSignal.timeout(12_000) }).catch(() => null);
    if (!r?.ok) return null; // lỗi tạm thời thì không nhớ
    const type = (r.headers.get('content-type') ?? '').split(';')[0], body = Buffer.from(await r.arrayBuffer());
    // Album không có bìa thì họ trả một biểu tượng chung 2212 byte.
    const good = /^image\/(jpeg|png|gif|webp)$/.test(type) && body.length < 400_000 && body.length !== 2212;
    await this.cache.redis.set(key, good ? `${type},${body.toString('base64')}` : '', 'EX', 7 * 86_400).catch(() => null);
    return good ? { type, body } : null;
  }
  async albums(d: FreeMusicDto) {
    if (d.q.trim() && !searchTokens(d.q).length) return { items: [], nextPage: null };
    const p = new URLSearchParams({ q: albumQuery(d.q, d.genre), rows: String(PAGE), page: String(d.page), output: 'json' });
    for (const f of ['identifier', 'title', 'creator', 'licenseurl']) p.append('fl[]', f);
    p.append('sort[]', 'downloads desc'); // độ khớp của họ hay đưa album lạ lên đầu; nhiều người nghe thì đáng tin hơn
    const r = (await this.get(`${config.archiveBase}/advancedsearch.php?${p}`)).response;
    return { items: r.docs.map(albumOf).filter((a: any) => a.license), nextPage: d.page < 50 && r.numFound > d.page * PAGE ? d.page + 1 : null };
  }
  async album(id: string) {
    if (!ID.test(id)) throw new NotFoundException('Không tìm thấy album');
    const m = await this.get(`${config.archiveBase}/metadata/${id}`);
    const ok = m.metadata && !m.is_dark && [m.metadata.collection].flat().some((c: string) => COLLECTIONS.includes(c)) && licenseName(one(m.metadata.licenseurl));
    if (!ok) throw new NotFoundException('Không tìm thấy album');
    return { ...albumOf(m.metadata), tracks: tracksOf(m) };
  }
}

@ApiTags('Nhạc tự do')
@Controller('free-music')
export class FreeMusicController {
  constructor(private readonly s: FreeMusicService) {}
  @Public() @Throttle({ default: { limit: 60 * config.rateLimitScale, ttl: 60_000 } }) @Get() albums(@Query() d: FreeMusicDto) { return this.s.albums(d); }
  @Public() @Throttle({ default: { limit: 400 * config.rateLimitScale, ttl: 60_000 } }) @Get(':id/cover') async cover(@Param('id') id: string, @Res() res: Response) {
    const c = await this.s.cover(id);
    if (!c) return void res.status(404).end();
    res.set({ 'Content-Type': c.type, 'Cache-Control': 'public, max-age=604800', 'Access-Control-Allow-Origin': '*', 'Cross-Origin-Resource-Policy': 'cross-origin' }).send(c.body);
  }
  @Public() @Throttle({ default: { limit: 60 * config.rateLimitScale, ttl: 60_000 } }) @Get(':id') album(@Param('id') id: string) { return this.s.album(id); }
}

@Module({ controllers: [FreeMusicController], providers: [FreeMusicService] })
export class FreeMusicModule {}
