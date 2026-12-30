import { Body, Controller, Delete, ForbiddenException, Get, HttpCode, Module, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { IsIn, IsOptional, IsString, Length, MaxLength } from 'class-validator';
import { AuthUser, Me, Public } from './auth.js';
import { config } from './config.js';
import { Db } from './infra.js';
import { ref, refOf, LibService, SyncModule } from './sync.js';
import { LICENSED, PageDto, PUBLIC_VIDEO, V, VideoModule, videoJson, VideoService } from './videos.js';

export class CommentDto { @ApiProperty() @IsString() @Length(1, 2000) body: string; }
export class LikesDto extends PageDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(120) q = '';
  @ApiPropertyOptional({ enum: ['newest', 'oldest', 'title'] }) @IsOptional() @IsIn(['newest', 'oldest', 'title']) sort: 'newest' | 'oldest' | 'title' = 'newest';
}
export class PlaylistDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(1000) description = '';
  @ApiProperty() @IsString() @Length(1, 100) title: string;
  @ApiPropertyOptional() @IsOptional() @IsIn(['public', 'private']) visibility = 'private';
}
export class PlaylistEditDto {
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(1000) description?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @Length(1, 100) title?: string;
  @ApiPropertyOptional() @IsOptional() @IsIn(['public', 'private']) visibility?: string;
}
/** Video người này còn được xem trong thư viện của mình. */
const SEEN = `v.status='ready' AND (c.owner_id=$1 OR (v.visibility<>'private' AND ${LICENSED}))`;
const Id = () => Param('id', ParseUUIDPipe);

@ApiTags('Thư viện và tương tác')
@ApiBearerAuth()
@Controller()
export class LibraryController {
  constructor(private readonly db: Db, private readonly videos: VideoService, private readonly lib: LibService) {}

  private list = async (sql: string, args: unknown[]) => ({ items: (await this.db.q(sql, args)).map(videoJson) });

  // Kênh
  @Public() @Get('channels/:id') async channel(@Id() id: string, @Me() u?: AuthUser) {
    const c = await this.db.one(
      `SELECT id,name,handle,description,created_at AS "createdAt",(SELECT count(*)::int FROM subscriptions WHERE channel_id=c.id) AS "subscriberCount",
        EXISTS(SELECT 1 FROM subscriptions WHERE channel_id=c.id AND user_id=$2) AS subscribed FROM channels c WHERE id=$1`, [id, u?.id ?? null]);
    if (!c) throw new NotFoundException('Không tìm thấy kênh');
    return c;
  }
  @Public() @Get('channels/:id/videos') channelVideos(@Id() id: string, @Query() p: PageDto) {
    return this.list(`SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id WHERE c.id=$1 AND ${PUBLIC_VIDEO} ORDER BY v.published_at DESC LIMIT $2 OFFSET $3`, [id, p.limit, p.offset]);
  }
  @HttpCode(204) @Put('channels/:id/subscription') async subscribe(@Id() id: string, @Me() u: AuthUser) {
    const c = await this.db.one('SELECT owner_id FROM channels WHERE id=$1', [id]);
    if (!c) throw new NotFoundException('Không tìm thấy kênh');
    if (c.owner_id === u.id) throw new ForbiddenException('Không thể tự theo dõi kênh của mình');
    await this.db.q('INSERT INTO subscriptions(user_id,channel_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [u.id, id]);
  }
  @HttpCode(204) @Delete('channels/:id/subscription') async unsubscribe(@Id() id: string, @Me() u: AuthUser) {
    await this.db.q('DELETE FROM subscriptions WHERE user_id=$1 AND channel_id=$2', [u.id, id]);
  }
  @Get('me/subscriptions') async subscriptions(@Me() u: AuthUser) {
    return { items: await this.db.q(`SELECT c.id,c.name,c.handle FROM subscriptions s JOIN channels c ON c.id=s.channel_id WHERE s.user_id=$1 ORDER BY lower(c.name)`, [u.id]) };
  }
  @Get('me/subscriptions/feed') subFeed(@Me() u: AuthUser, @Query() p: PageDto) {
    return this.list(`SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id JOIN subscriptions s ON s.channel_id=c.id AND s.user_id=$1
      WHERE ${PUBLIC_VIDEO} ORDER BY v.published_at DESC LIMIT $2 OFFSET $3`, [u.id, p.limit, p.offset]);
  }

  // Yêu thích
  @HttpCode(204) @Put('videos/:id/like') async like(@Param('id') id: string, @Me() u: AuthUser) {
    const r = refOf(id); await this.lib.ensure(r, u.id); await this.lib.now((t, at) => this.lib.like(t, u.id, r, true, at));
  }
  @HttpCode(204) @Delete('videos/:id/like') async unlike(@Param('id') id: string, @Me() u: AuthUser) {
    const r = refOf(id); await this.lib.now((t, at) => this.lib.like(t, u.id, r, false, at));
  }
  /** Trạng thái thích của video YouTube (video trong kho đã có sẵn ở chi tiết video). */
  @Get('me/youtube/:id') async ytState(@Param('id') id: string, @Me() u: AuthUser) {
    return this.db.one(`SELECT EXISTS(SELECT 1 FROM yt_likes WHERE user_id=$1 AND video_id=$2) AS liked, coalesce((SELECT position_s FROM yt_history WHERE user_id=$1 AND video_id=$2),0) AS "positionS"`, [u.id, ref('youtube', id).id]);
  }
  @Get('me/likes') likes(@Me() u: AuthUser, @Query() p: LikesDto) {
    return this.lib.list(`SELECT * FROM (SELECT 'tuber' AS source,v.id::text AS id,l.created_at AS at,v.title FROM likes l JOIN videos v ON v.id=l.video_id JOIN channels c ON c.id=v.channel_id WHERE l.user_id=$1 AND ${SEEN}
      UNION ALL SELECT 'youtube',l.video_id,l.created_at,e.meta->>'title' FROM yt_likes l JOIN ext_videos e ON e.id=l.video_id WHERE l.user_id=$1) x
      WHERE $4='' OR lower(unaccent(title)) LIKE '%'||replace(replace(lower(unaccent($4)),'%',''),'_','')||'%'
      ORDER BY ${{ newest: 'at DESC', oldest: 'at', title: 'lower(unaccent(title))' }[p.sort]}, id LIMIT $2 OFFSET $3`, [u.id, p.limit, p.offset, p.q.trim()], u.id);
  }
  @Get('me/videos') uploads(@Me() u: AuthUser, @Query() p: PageDto) {
    return this.list(`SELECT ${V} FROM videos v JOIN channels c ON c.id=v.channel_id WHERE c.owner_id=$1 ORDER BY v.created_at DESC LIMIT $2 OFFSET $3`, [u.id, p.limit, p.offset]);
  }

  // Lịch sử
  @Get('me/history') history(@Me() u: AuthUser, @Query() p: PageDto) {
    return this.lib.list(`SELECT 'tuber' AS source,v.id::text AS id,h.position_s,h.updated_at AS at FROM watch_history h JOIN videos v ON v.id=h.video_id JOIN channels c ON c.id=v.channel_id WHERE h.user_id=$1 AND ${SEEN}
      UNION ALL SELECT 'youtube',video_id,position_s,updated_at FROM yt_history WHERE user_id=$1 ORDER BY at DESC, id LIMIT $2 OFFSET $3`, [u.id, p.limit, p.offset], u.id);
  }
  @Get('me/continue') continueWatching(@Me() u: AuthUser) {
    return this.lib.list(`SELECT 'tuber' AS source,v.id::text AS id,h.position_s,h.updated_at AS at FROM watch_history h JOIN videos v ON v.id=h.video_id JOIN channels c ON c.id=v.channel_id
      WHERE h.user_id=$1 AND ${SEEN} AND v.kind='video' AND h.position_s>5 AND h.position_s<0.95*v.duration_s
      UNION ALL SELECT 'youtube',h.video_id,h.position_s,h.updated_at FROM yt_history h JOIN ext_videos e ON e.id=h.video_id
      WHERE h.user_id=$1 AND h.position_s>5 AND h.position_s<0.95*(e.meta->>'durationS')::float8 AND coalesce(e.meta->>'kind','video')<>'short' ORDER BY at DESC LIMIT 12`, [u.id], u.id);
  }
  @HttpCode(204) @Delete('me/history') async clearHistory(@Me() u: AuthUser) { await this.lib.now((t, at) => this.lib.forget(t, u.id, null, at)); }
  @HttpCode(204) @Delete('me/history/:id') async removeHistory(@Param('id') id: string, @Me() u: AuthUser) { const r = refOf(id); await this.lib.now((t, at) => this.lib.forget(t, u.id, r, at)); }

  // Bình luận
  @Public() @Get('videos/:id/comments') async comments(@Id() id: string, @Query() p: PageDto, @Me() u?: AuthUser) {
    await this.videos.visible(id, u?.id);
    return { items: await this.db.q(
      `SELECT m.id,m.body,m.created_at AS "createdAt",c.id AS "channelId",c.name AS author,coalesce(m.user_id=$4,false) AS mine FROM comments m JOIN channels c ON c.owner_id=m.user_id
       WHERE m.video_id=$1 ORDER BY m.created_at DESC LIMIT $2 OFFSET $3`, [id, p.limit, p.offset, u?.id ?? null]) };
  }
  @Throttle({ default: { limit: 15 * config.rateLimitScale, ttl: 60_000 } }) @Post('videos/:id/comments') async comment(@Id() id: string, @Me() u: AuthUser, @Body() d: CommentDto) {
    await this.videos.visible(id, u.id);
    return this.db.one('INSERT INTO comments(video_id,user_id,body) VALUES ($1,$2,$3) RETURNING id,body,created_at AS "createdAt"', [id, u.id, d.body.trim()]);
  }
  @HttpCode(204) @Delete('comments/:id') async removeComment(@Id() id: string, @Me() u: AuthUser) {
    const r = await this.db.one(`DELETE FROM comments m USING videos v, channels c WHERE m.id=$1 AND v.id=m.video_id AND c.id=v.channel_id AND (m.user_id=$2 OR c.owner_id=$2) RETURNING m.id`, [id, u.id]);
    if (!r) throw new NotFoundException('Không tìm thấy bình luận');
  }

  // Playlist
  @Get('me/playlists') async playlists(@Me() u: AuthUser) {
    return { items: await this.db.q(`SELECT id,title,description,visibility,version,updated_at AS "updatedAt",(SELECT count(*)::int FROM playlist_items WHERE playlist_id=p.id) AS count,
      ARRAY(SELECT coalesce(video_id::text,yt_id) FROM playlist_items WHERE playlist_id=p.id) AS "videoIds" FROM playlists p WHERE user_id=$1 ORDER BY updated_at DESC`, [u.id]) };
  }
  @Post('playlists') createPlaylist(@Me() u: AuthUser, @Body() d: PlaylistDto) { return this.lib.now((t, at) => this.lib.createPlaylist(t, u.id, d, at)); }
  @Public() @Get('playlists/:id') async playlist(@Id() id: string, @Me() u?: AuthUser) {
    const p = await this.db.one('SELECT id,title,description,visibility,version,user_id FROM playlists WHERE id=$1', [id]);
    if (!p || (p.visibility === 'private' && p.user_id !== u?.id)) throw new NotFoundException('Không tìm thấy playlist');
    const { items } = await this.lib.list(`SELECT CASE WHEN i.yt_id IS NULL THEN 'tuber' ELSE 'youtube' END AS source,coalesce(i.video_id::text,i.yt_id) AS id FROM playlist_items i LEFT JOIN videos v ON v.id=i.video_id LEFT JOIN channels c ON c.id=v.channel_id
      WHERE i.playlist_id=$1 AND (i.yt_id IS NOT NULL OR (v.status='ready' AND (c.owner_id=$2 OR (v.visibility<>'private' AND ${LICENSED})))) ORDER BY i.position LIMIT 1000`, [id, u?.id ?? null], u?.id);
    return { id: p.id, title: p.title, description: p.description, visibility: p.visibility, version: p.version, isOwner: p.user_id === u?.id, items };
  }
  private found(r: unknown) { if (r === 'gone') throw new NotFoundException('Không tìm thấy playlist'); }
  @Patch('playlists/:id') async editPlaylist(@Id() id: string, @Me() u: AuthUser, @Body() d: PlaylistEditDto) {
    this.found(await this.lib.now((t, at) => this.lib.editPlaylist(t, u.id, id, d, at)));
    return this.db.one('SELECT id,title,description,visibility,version FROM playlists WHERE id=$1', [id]);
  }
  @HttpCode(204) @Delete('playlists/:id') async removePlaylist(@Id() id: string, @Me() u: AuthUser) { this.found(await this.lib.now((t, at) => this.lib.removePlaylist(t, u.id, id, at))); }
  @HttpCode(204) @Put('playlists/:id/items/:videoId') async addItem(@Id() id: string, @Param('videoId') vid: string, @Me() u: AuthUser) {
    const r = refOf(vid); await this.lib.ensure(r, u.id); this.found(await this.lib.now((t, at) => this.lib.item(t, u.id, id, r, true, at)));
  }
  @HttpCode(204) @Delete('playlists/:id/items/:videoId') async removeItem(@Id() id: string, @Param('videoId') vid: string, @Me() u: AuthUser) {
    const r = refOf(vid); this.found(await this.lib.now((t, at) => this.lib.item(t, u.id, id, r, false, at)));
  }

  // Thông báo
  @Get('me/notifications') async notifications(@Me() u: AuthUser) {
    const items = await this.db.q(
      `SELECT n.id,n.type,n.created_at AS "createdAt",n.read_at IS NOT NULL AS read,v.id AS "videoId",v.title,c.name AS "channelName" FROM notifications n
       JOIN videos v ON v.id=n.video_id JOIN channels c ON c.id=v.channel_id WHERE n.user_id=$1 AND ${PUBLIC_VIDEO} ORDER BY n.created_at DESC LIMIT 50`, [u.id]);
    return { unread: items.filter((i) => !i.read).length, items };
  }
  @HttpCode(204) @Post('me/notifications/read') async read(@Me() u: AuthUser) {
    await this.db.q('UPDATE notifications SET read_at=now() WHERE user_id=$1 AND read_at IS NULL', [u.id]);
  }
}

@Module({ imports: [VideoModule, SyncModule], controllers: [LibraryController] })
export class LibraryModule {}
