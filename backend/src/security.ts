import { createHash, createHmac, randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { config } from './config.js';

const scryptP = promisify(scrypt) as (p: string, s: Buffer, n: number, o: object) => Promise<Buffer>;
const N = 32768, R = 8, P = 1;
const opts = { N, r: R, p: P, maxmem: 128 * N * R * 2 };

export async function hashPassword(pw: string): Promise<string> {
  const salt = randomBytes(16);
  const key = await scryptP(pw.normalize('NFKC'), salt, 32, opts);
  return `scrypt$${N}$${salt.toString('base64')}$${key.toString('base64')}`;
}
export async function verifyPassword(pw: string, stored: string): Promise<boolean> {
  const [, , salt, key] = stored.split('$');
  const expected = Buffer.from(key, 'base64');
  const got = await scryptP(pw.normalize('NFKC'), Buffer.from(salt, 'base64'), 32, opts);
  return timingSafeEqual(got, expected);
}
export const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');
export const randomToken = () => randomBytes(32).toString('base64url');
export const keyedHash = (s: string) => createHmac('sha256', config.mediaSecret).update(s).digest('hex').slice(0, 32);

const HALF_DAY = 12 * 3600;
/** Token media nằm trong đường dẫn để mọi segment HLS tương đối đều kế thừa. Hết hạn sau 12–24 giờ. */
export function mediaToken(videoId: string, nowS = Math.floor(Date.now() / 1000)): string {
  const exp = (Math.floor(nowS / HALF_DAY) + 2) * HALF_DAY;
  return `${exp}-${keyedHash(`media|${videoId}|${exp}`)}`;
}
export function checkMediaToken(token: string, videoId: string, nowS = Math.floor(Date.now() / 1000)): boolean {
  const m = /^(\d{9,11})-([0-9a-f]{32})$/.exec(token);
  if (!m || Number(m[1]) < nowS) return false;
  return timingSafeEqual(Buffer.from(m[2]), Buffer.from(keyedHash(`media|${videoId}|${m[1]}`)));
}
export const mediaUrl = (videoId: string, file: string) =>
  `${config.publicBaseUrl}/media/${mediaToken(videoId)}/${videoId}/${file}`;
