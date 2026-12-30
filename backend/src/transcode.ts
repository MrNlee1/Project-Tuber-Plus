import { spawn } from 'node:child_process';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { config } from './config.js';

/** Chỉ cho FFmpeg đọc file cục bộ thuộc các container video thật. Chặn playlist độc hại trỏ tới URL hoặc file khác. */
const SAFE_INPUT = ['-protocol_whitelist', 'file', '-format_whitelist', 'mov,mp4,m4a,3gp,3g2,mj2,matroska,webm,mpegts,avi'];

function run(bin: string, args: string[], timeoutMs: number): Promise<string> {
  return new Promise((ok, fail) => {
    const p = spawn(bin, args, { windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
    let out = '', err = '';
    const t = setTimeout(() => p.kill('SIGKILL'), timeoutMs);
    p.stdout.on('data', (d) => (out += d));
    p.stderr.on('data', (d) => (err = (err + d).slice(-4000)));
    p.on('error', (e) => { clearTimeout(t); fail(e); });
    p.on('close', (c) => { clearTimeout(t); c === 0 ? ok(out) : fail(new Error(`${bin} thoát mã ${c}: ${err.slice(-600)}`)); });
  });
}

export type Probe = { durationS: number; width: number; height: number; fps: number; hasAudio: boolean };

export async function probe(file: string): Promise<Probe> {
  const j = JSON.parse(await run(config.ffprobe, ['-v', 'error', ...SAFE_INPUT, '-show_format', '-show_streams', '-of', 'json', file], 60_000));
  const v = j.streams?.find((s: any) => s.codec_type === 'video' && !s.disposition?.attached_pic);
  const durationS = Number(j.format?.duration ?? v?.duration);
  if (!v || !(durationS > 0.5)) throw new Error('File không có luồng video hợp lệ');
  const rot = Math.abs(Number(v.side_data_list?.find((s: any) => s.rotation != null)?.rotation ?? 0)) % 180 === 90;
  const [a, b] = String(v.avg_frame_rate ?? '30/1').split('/').map(Number);
  return {
    durationS, width: rot ? v.height : v.width, height: rot ? v.width : v.height,
    fps: Math.min(60, Math.max(1, b ? a / b : 30)), hasAudio: j.streams.some((s: any) => s.codec_type === 'audio'),
  };
}

export type Rendition = { name: string; width: number; height: number; bitrateK: number };
const LADDER = [[1080, 4800], [720, 2600], [480, 1200], [360, 700]] as const;
const even = (n: number) => Math.max(2, Math.round(n / 2) * 2);

/** Mức chất lượng tính theo cạnh ngắn, không phóng to quá nguồn. */
export function ladder(width: number, height: number): Rendition[] {
  const short = Math.min(width, height);
  let steps: (readonly [number, number])[] = LADDER.filter(([h]) => h <= short);
  if (!steps.length) steps = [[even(short), 500]];
  return steps.map(([s, b]) => ({ name: `${s}p`, width: even((width * s) / short), height: even((height * s) / short), bitrateK: b }));
}

export async function transcode(input: string, outDir: string, p: Probe): Promise<Rendition[]> {
  const rs = ladder(p.width, p.height);
  for (const r of rs) await mkdir(join(outDir, 'hls', r.name), { recursive: true });
  const split = `[0:v:0]split=${rs.length}${rs.map((_, i) => `[s${i}]`).join('')};` +
    rs.map((r, i) => `[s${i}]scale=${r.width}:${r.height}:flags=bicubic,setsar=1,format=yuv420p[v${i}]`).join(';');
  const args = ['-y', '-v', 'error', ...SAFE_INPUT, '-i', input, '-filter_complex', split];
  rs.forEach((r, i) => {
    args.push('-map', `[v${i}]`, ...(p.hasAudio ? ['-map', '0:a:0'] : []));
    args.push(`-c:v:${i}`, 'libx264', `-b:v:${i}`, `${r.bitrateK}k`, `-maxrate:v:${i}`, `${Math.round(r.bitrateK * 1.2)}k`, `-bufsize:v:${i}`, `${r.bitrateK * 2}k`);
  });
  args.push('-preset', 'veryfast', '-profile:v', 'high', '-force_key_frames', 'expr:gte(t,n_forced*4)', '-sc_threshold', '0');
  if (p.hasAudio) args.push('-c:a', 'aac', '-b:a', '128k', '-ac', '2', '-ar', '48000');
  args.push('-map_metadata', '-1', '-f', 'hls', '-hls_time', '4', '-hls_playlist_type', 'vod', '-hls_segment_type', 'fmp4', '-hls_flags', 'independent_segments',
    '-hls_fmp4_init_filename', 'init.mp4', '-hls_segment_filename', join(outDir, 'hls', '%v', 'seg_%05d.m4s').replaceAll('\\', '/'),
    '-master_pl_name', 'master.m3u8', '-var_stream_map', rs.map((r, i) => `v:${i}${p.hasAudio ? `,a:${i}` : ''},name:${r.name}`).join(' '),
    join(outDir, 'hls', '%v', 'index.m3u8').replaceAll('\\', '/'));
  await run(config.ffmpeg, args, Math.max(600_000, p.durationS * 20_000));
  await run(config.ffmpeg, ['-y', '-v', 'error', ...SAFE_INPUT, '-ss', String(Math.min(p.durationS * 0.2, 30)), '-i', input, '-frames:v', '1',
    '-vf', p.width >= p.height ? 'scale=640:360:force_original_aspect_ratio=increase,crop=640:360' : 'scale=405:720:force_original_aspect_ratio=increase,crop=404:720',
    '-q:v', '4', join(outDir, 'thumb.jpg')], 60_000);
  if (p.hasAudio) await run(config.ffmpeg, ['-y', '-v', 'error', ...SAFE_INPUT, '-i', input, '-map', '0:a:0', '-vn', '-map_metadata', '-1', '-c:a', 'aac', '-b:a', '128k', '-ac', '2', '-ar', '48000', '-movflags', '+faststart', join(outDir, 'audio.m4a')], Math.max(600_000, p.durationS * 5_000));
  const master = await readFile(join(outDir, 'hls', 'master.m3u8'), 'utf8');
  if (!master.includes('#EXT-X-STREAM-INF')) throw new Error('Playlist HLS không hợp lệ');
  return rs;
}

/** Tạo audio.m4a cho video đã xử lý từ trước, chép nguyên tiếng từ HLS do chính máy chủ tạo. false: video không có tiếng. */
export async function audioFromHls(dir: string, rendition: string): Promise<boolean> {
  const src = join(dir, 'hls', rendition, 'index.m3u8'), only = ['-protocol_whitelist', 'file', '-allowed_extensions', 'ALL'];
  const j = JSON.parse(await run(config.ffprobe, ['-v', 'error', ...only, '-show_streams', '-of', 'json', src], 60_000));
  if (!j.streams.some((s: any) => s.codec_type === 'audio')) return false;
  const tmp = join(dir, `audio-${process.pid}.tmp.m4a`);
  await run(config.ffmpeg, ['-y', '-v', 'error', ...only, '-i', src, '-map', '0:a:0', '-vn', '-c:a', 'copy', '-movflags', '+faststart', tmp], 600_000);
  await rename(tmp, join(dir, 'audio.m4a'));
  return true;
}

/** Chuẩn hóa SRT/VTT thành WebVTT sạch; ném lỗi khi không có cue nào. */
export function toVtt(text: string): string {
  const src = text.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n');
  const cues: string[] = [];
  for (const block of src.split(/\n{2,}/)) {
    const lines = block.split('\n');
    const i = lines.findIndex((l) => l.includes('-->'));
    if (i < 0) continue;
    const m = /^\s*((?:\d+:)?\d{1,2}:\d{2}[.,]\d{3})\s*-->\s*((?:\d+:)?\d{1,2}:\d{2}[.,]\d{3})/.exec(lines[i]);
    const body = lines.slice(i + 1).join('\n').replace(/<[^>]*>/g, '').trim();
    if (m && body) cues.push(`${m[1].replace(',', '.')} --> ${m[2].replace(',', '.')}\n${body}`);
  }
  if (!cues.length) throw new Error('File phụ đề không có nội dung hợp lệ');
  return `WEBVTT\n\n${cues.join('\n\n')}\n`;
}
export async function writeSubtitle(dir: string, lang: string, text: string) {
  await mkdir(join(dir, 'subs'), { recursive: true });
  await writeFile(join(dir, 'subs', `${lang}.vtt`), toVtt(text));
}
