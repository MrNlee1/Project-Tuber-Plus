import { DeleteObjectsCommand, GetObjectCommand, ListObjectsV2Command, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { Global, Injectable, Module } from '@nestjs/common';
import type { NextFunction, Request, Response } from 'express';
import { createReadStream } from 'node:fs';
import { cp, mkdir, readdir, rm, stat } from 'node:fs/promises';
import { join, relative, sep } from 'node:path';
import { pipeline } from 'node:stream/promises';
import type { Readable } from 'node:stream';
import { config } from './config.js';
import { checkMediaToken } from './security.js';

const TYPES: Record<string, string> = {
  m3u8: 'application/vnd.apple.mpegurl', m4s: 'video/iso.segment', mp4: 'video/mp4', m4a: 'audio/mp4', jpg: 'image/jpeg', vtt: 'text/vtt; charset=utf-8',
};
const typeOf = (f: string) => TYPES[f.split('.').pop()!] ?? 'application/octet-stream';

async function walk(dir: string): Promise<string[]> {
  const out: string[] = [];
  for (const e of await readdir(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    e.isDirectory() ? out.push(...(await walk(p))) : out.push(p);
  }
  return out;
}

/** Media đã xử lý nằm ở videos/<id>/... trên đĩa hoặc S3. File gốc không bao giờ được phục vụ ra ngoài. */
@Injectable()
export class Storage {
  readonly tmp = join(config.dataDir, 'tmp');
  private readonly root = join(config.dataDir, 'media');
  private readonly s3 = config.storageDriver === 's3'
    ? new S3Client({ endpoint: config.s3.endpoint, region: config.s3.region, forcePathStyle: true, credentials: { accessKeyId: config.s3.accessKeyId, secretAccessKey: config.s3.secretAccessKey } })
    : null;

  async init() {
    await mkdir(this.tmp, { recursive: true });
    await mkdir(this.root, { recursive: true });
  }

  /** Đưa cả thư mục lên kho; playlist chính ghi sau cùng để client không thấy trạng thái dở dang. */
  async putDir(videoId: string, dir: string) {
    if (!this.s3) {
      await cp(dir, join(this.root, 'videos', videoId), { recursive: true });
      return;
    }
    const files = (await walk(dir)).sort((a, b) => Number(a.endsWith('master.m3u8')) - Number(b.endsWith('master.m3u8')));
    for (const f of files) {
      const key = `videos/${videoId}/${relative(dir, f).split(sep).join('/')}`;
      await this.s3.send(new PutObjectCommand({ Bucket: config.s3.bucket, Key: key, Body: createReadStream(f), ContentLength: (await stat(f)).size, ContentType: typeOf(f) }));
    }
  }

  /** Đường dẫn trên đĩa; null khi media nằm ở S3. */
  localDir(videoId: string): string | null { return this.s3 ? null : join(this.root, 'videos', videoId); }

  async removeVideo(videoId: string) {
    if (!/^[0-9a-f-]{36}$/.test(videoId)) throw new Error('videoId không hợp lệ');
    if (!this.s3) return rm(join(this.root, 'videos', videoId), { recursive: true, force: true });
    for (;;) {
      const l = await this.s3.send(new ListObjectsV2Command({ Bucket: config.s3.bucket, Prefix: `videos/${videoId}/` }));
      if (!l.Contents?.length) return;
      await this.s3.send(new DeleteObjectsCommand({ Bucket: config.s3.bucket, Delete: { Objects: l.Contents.map((o) => ({ Key: o.Key! })) } }));
    }
  }

  /** GET /media/<token>/<videoId>/<file> */
  handler = async (req: Request, res: Response, next: NextFunction) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') return next();
    const m = /^\/([0-9a-f-]+)\/([0-9a-f-]{36})\/((?:[A-Za-z0-9_-]+\/)*[A-Za-z0-9_-]+\.(?:m3u8|m4s|mp4|m4a|jpg|vtt))$/.exec(req.path);
    if (!m || !checkMediaToken(m[1], m[2])) return void res.status(403).json({ statusCode: 403, message: 'Liên kết media không hợp lệ hoặc đã hết hạn' });
    res.setHeader('Content-Type', typeOf(m[3]));
    res.setHeader('Cache-Control', 'public, max-age=43200, immutable');
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Cross-Origin-Resource-Policy', 'cross-origin');
    const key = `videos/${m[2]}/${m[3]}`;
    if (!this.s3) {
      return void res.sendFile(key, { root: this.root, cacheControl: false, dotfiles: 'deny' }, (e: any) => {
        if (e && !res.headersSent) { res.removeHeader('Cache-Control'); res.status(404).json({ statusCode: 404, message: 'Không tìm thấy' }); }
      });
    }
    try {
      const o = await this.s3.send(new GetObjectCommand({ Bucket: config.s3.bucket, Key: key, Range: req.headers.range }));
      if (o.ContentRange) { res.status(206); res.setHeader('Content-Range', o.ContentRange); }
      if (o.ContentLength != null) res.setHeader('Content-Length', o.ContentLength);
      res.setHeader('Accept-Ranges', 'bytes');
      if (req.method === 'HEAD') return void res.end();
      await pipeline(o.Body as Readable, res);
    } catch (e: any) {
      if (!res.headersSent) { res.removeHeader('Cache-Control'); res.status(e?.$metadata?.httpStatusCode === 416 ? 416 : 404).end(); }
    }
  };
}

@Global()
@Module({ providers: [Storage], exports: [Storage] })
export class StorageModule {}
