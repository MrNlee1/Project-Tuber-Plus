import { resolve } from 'node:path';

const env = process.env;
const prod = env.NODE_ENV === 'production';

function secret(name: string): string {
  const v = env[name] ?? '';
  if (v.length < 32) throw new Error(`${name} phải có tối thiểu 32 ký tự`);
  return v;
}

export const config = {
  prod,
  port: Number(env.PORT ?? 8080),
  host: env.HOST ?? (prod ? '0.0.0.0' : '127.0.0.1'),
  publicBaseUrl: (env.PUBLIC_BASE_URL ?? `http://localhost:${env.PORT ?? 8080}`).replace(/\/$/, ''),
  corsOrigins: (env.CORS_ORIGINS ?? '').split(',').map((s) => s.trim()).filter(Boolean),
  databaseUrl: env.DATABASE_URL ?? 'postgres://tuber:tuber@127.0.0.1:5432/tuber',
  redisUrl: env.REDIS_URL ?? 'redis://127.0.0.1:6379',
  jwtSecret: secret('JWT_SECRET'),
  mediaSecret: secret('MEDIA_SECRET'),
  workerMode: (env.WORKER_MODE ?? 'inline') as 'inline' | 'api' | 'worker',
  storageDriver: (env.STORAGE_DRIVER ?? 'local') as 'local' | 's3',
  dataDir: resolve(env.DATA_DIR ?? '.data'),
  s3: {
    endpoint: env.S3_ENDPOINT || undefined,
    region: env.S3_REGION ?? 'auto',
    bucket: env.S3_BUCKET ?? '',
    accessKeyId: env.S3_ACCESS_KEY ?? '',
    secretAccessKey: env.S3_SECRET_KEY ?? '',
  },
  maxUploadBytes: Number(env.MAX_UPLOAD_MB ?? 2048) * 1024 * 1024,
  trustProxy: Number(env.TRUST_PROXY ?? 0),
  youtubeApiKey: env.YOUTUBE_API_KEY ?? '',
  youtubeRegion: env.YOUTUBE_REGION ?? 'VN',
  youtubeApiBase: env.YOUTUBE_API_BASE ?? 'https://www.googleapis.com/youtube/v3',
  archiveBase: env.ARCHIVE_BASE ?? 'https://archive.org',
  ffmpeg: env.FFMPEG_PATH ?? 'ffmpeg',
  ffprobe: env.FFPROBE_PATH ?? 'ffprobe',
  /** Hệ số nới giới hạn tần suất; chỉ dùng khi đo tải. */
  rateLimitScale: Number(env.RATE_LIMIT_SCALE ?? 1),
};
