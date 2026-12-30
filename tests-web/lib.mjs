import { chromium } from 'playwright-core';
import { execFile } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
export const WEB = process.env.WEB ?? 'http://localhost:5173', API = process.env.API ?? 'http://localhost:8080';
if (![WEB, API].every((u) => /^http:\/\/(localhost|127\.0\.0\.1):/.test(u) || process.env.MA && /^https:\/\/[\w.-]+\.ts\.net$/.test(u))) throw new Error('Chỉ chạy trên máy cục bộ');
export const shots = fileURLToPath(new URL('../evidence/web/', import.meta.url));
mkdirSync(shots, { recursive: true });
export const results = [];
export const browser = await chromium.launch({ channel: process.env.CHANNEL ?? 'msedge', headless: true, args: [...(process.env.IP ? [`--host-resolver-rules=MAP *.ts.net ${process.env.IP}`] : []) /* đi qua internet thật thay vì đường nội bộ của Tailscale */, ...(process.env.AUTOPLAY === 'that' ? ['--autoplay-policy=document-user-activation-required'] : ['--autoplay-policy=no-user-gesture-required'])] });
// Kiểm qua bản chia sẻ (deploy/chia-se.mjs --thu): đặt MA là mã trong link.
if (process.env.MA && !process.env.NGOAI) { const old = browser.newContext.bind(browser), ve = createHash('sha256').update(`ve:${process.env.MA}`).digest('hex'); browser.newContext = async (o) => { const c = await old(o); await c.addCookies([{ name: 've', value: ve, url: WEB }]); return c; }; }
let fails = 0;
export const check = async (t, name, fn, page) => {
  const s = Date.now();
  try { const note = await fn(); results.push({ t, name, ok: true, ms: Date.now() - s, note }); console.log(`ĐẠT   ${t} ${name}${note ? ` — ${note}` : ''}`); return true; }
  catch (e) { if (page) await page.screenshot({ path: `${shots}loi-${++fails}.png` }).catch(() => {}); results.push({ t, name, ok: false, ms: Date.now() - s, note: e.message.split('\n')[0] }); console.log(`LỖI   ${t} ${name} — ${e.message.split('\n').slice(0, 3).join(' | ')}`); return false; }
};
export const ok = (c, m) => { if (!c) throw new Error(m); };
export async function until(fn, what, ms = 15000, every = 120) { const end = Date.now() + ms; let v; while (Date.now() < end) { v = await fn(); if (v) return v; await new Promise((r) => setTimeout(r, every)); } throw new Error(`Quá hạn chờ: ${what}`); }
export const hosts = new Set(), errors = [];
export async function open(name, opt = {}, path = '') {
  const ctx = await browser.newContext({ locale: 'vi-VN', viewport: { width: 1366, height: 768 }, ...opt });
  const p = await ctx.newPage(); p.setDefaultTimeout(12000);
  p.on('request', (r) => { const u = new URL(r.url()); if (u.protocol.startsWith('http')) hosts.add(u.host); });
  p.on('pageerror', (e) => errors.push(`${name}: ${e.message}`));
  p.on('console', (m) => { if (m.type() === 'error') errors.push(`${name}: ${m.text()}`); });
  await p.goto(`${WEB}/${process.env.NGOAI ? `?ma=${process.env.MA}` : ''}${path}`); await a11y(p);
  return p;
}
/** Bật cây trợ năng đúng cách người dùng trình đọc màn hình bật, để tìm nút theo tên. */
export async function a11y(p) { await p.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 }); await p.evaluate(() => { const e = document.querySelector('flt-semantics-placeholder'), b = e.getBoundingClientRect(); /* bản điện thoại đòi bấm đúng giữa */ e.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: b.x + b.width / 2, clientY: b.y + b.height / 2 })); }); await p.waitForSelector('flt-semantics', { state: 'attached' }); }
export const video = (p) => p.evaluate(() => { const a = document.querySelector('body > audio'), v = a?.currentSrc && !a.currentSrc.startsWith('data:') ? a : document.querySelector('video'), x = document.querySelector('video') ?? v; return v && { tag: v.tagName, n: document.querySelectorAll('video').length, t: v.currentTime, d: v.duration, paused: v.paused, muted: v.muted, h: x.videoHeight, w: x.videoWidth, rate: v.playbackRate, tracks: [...x.textTracks].map((t) => ({ mode: t.mode, cue: t.activeCues?.[0]?.text })), ms: navigator.mediaSession.metadata?.title, state: navigator.mediaSession.playbackState, pip: document.pictureInPictureElement === x }; });
/** Trạng thái trình phát YouTube nhúng, đọc trong khung của nó. */
export const ytState = (f) => f.evaluate(() => { const v = document.querySelector('video'), m = document.getElementById('movie_player'); return { id: m?.getVideoData?.().video_id, t: v?.currentTime ?? 0, d: v?.duration ?? 0, paused: v?.paused ?? true, ad: !!document.querySelector('.ad-showing') }; }).catch(() => null);
/** Tua bằng chính trình phát, như kéo thanh thời gian. */
export const ytNearEnd = (f) => f.evaluate(() => { const m = document.getElementById('movie_player'); m.seekTo(m.getDuration() - 3, true); });
export const btn = (p, n) => p.getByRole('button', { name: n }).first();
/** Có chữ này trên trang, dù nằm trong nhãn của nút hay trong đoạn văn. */
export const says = (p, re, ms = 12000) => until(() => p.evaluate(([s, f]) => { const r = new RegExp(s, f); for (const e of document.querySelectorAll('flt-semantics')) { const t = e.getAttribute('aria-label') ?? (e.children.length ? '' : e.textContent); if (r.test(t)) return t || true; } for (const e of document.querySelectorAll('flt-semantics span')) if (r.test(e.textContent)) return e.textContent; }, [re.source, re.flags]), `chữ ${re}`, ms);
export const shot = (p, n) => p.screenshot({ path: `${shots}${n}.png` });
export const call = async (m, path, body, token) => { const r = await fetch(API + path, { method: m, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(body ? { 'content-type': 'application/json' } : {}) }, body: body && JSON.stringify(body) }); if (!r.ok) throw new Error(`${m} ${path} ${r.status}`); return r.status === 204 ? null : r.json(); };
export async function account(name = 'Kiểm Thử') { const u = { name, email: `t-${randomBytes(5).toString('hex')}@example.test`, password: randomBytes(12).toString('hex') }; const s = await call('POST', '/auth/register', u); return { ...u, token: s.accessToken }; }
export async function login(p, u) { await p.goto(`${WEB}/#/login`); await fill(p, 'Email', u.email); await fill(p, 'Mật khẩu', u.password); await p.keyboard.press('Enter'); await until(async () => !p.url().includes('/login'), 'rời trang đăng nhập'); }
export async function fill(p, label, text) { const f = p.getByLabel(label, { exact: true }).first(); await tap(p, f); await p.waitForTimeout(150); await f.pressSequentially(text, { delay: 8 }); }
export const run = promisify(execFile);
/** Bấm bằng toạ độ như chuột thật; Flutter tự xác định phần tử theo vị trí. */
export async function tap(p, loc) { loc = typeof loc === 'string' || loc instanceof RegExp ? btn(p, loc) : loc; await loc.waitFor({ state: 'attached' }); const b = await loc.boundingBox(); await p.mouse.click(b.x + b.width / 2, b.y + b.height / 2); }
/** Nút trên trình phát: đưa chuột vào khung hình để hiện thanh điều khiển rồi bấm. */
export async function ctl(p, name) { const b = await p.getByRole('group', { name: /Khung video/ }).first().boundingBox(); await p.mouse.move(b.x + 80, b.y + 60); await p.mouse.move(b.x + 100, b.y + 80, { steps: 3 }); await tap(p, name); }
export async function menu(p, name) { const m = p.getByRole('menuitem', { name }).first(); await m.waitFor({ state: 'attached' }); await p.waitForTimeout(350); await tap(p, m); await p.waitForTimeout(350); }
