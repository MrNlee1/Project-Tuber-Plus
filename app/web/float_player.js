// Chạy trong cửa sổ nổi: trình phát nhúng chính thức của YouTube, đủ điều khiển và quảng cáo của YouTube, không phủ gì lên trên.
const say = (o) => parent.postMessage({ tuber: 'float', ...o }, location.origin);
const q = new URLSearchParams(location.search);
let yt, quiet = false; // tắt phụ đề tự bật một lần cho mỗi video, giống khung trong trang
let played = false, silent = false; // silent: trình duyệt chỉ cho tự phát khi tắt tiếng
const quietStart = () => { if (played || silent || !yt?.mute) return; silent = true; yt.mute(); yt.playVideo(); say({ silent: true }); };
const tick = () => {
  if (!yt?.getPlayerState) return;
  if (silent && yt.isMuted?.() === false && yt.getPlayerState() === 1) { silent = false; say({ silent: false }); } // người xem tự bật tiếng bằng nút của YouTube
  say({ state: yt.getPlayerState(), t: yt.getCurrentTime() || 0, d: yt.getDuration() || 0, title: yt.getVideoData?.().title ?? '', id: yt.getVideoData?.().video_id ?? '' });
};
window.onYouTubeIframeAPIReady = () => {
  yt = new YT.Player('p', {
    width: '100%', height: '100%', videoId: q.get('v'),
    playerVars: { autoplay: 1, playsinline: 1, hl: 'vi', start: Math.floor(Number(q.get('t')) || 0), origin: location.origin, ...(q.get('m') ? { mute: 1 } : {}) },
    events: {
      onReady: (e) => { e.target.playVideo(); setInterval(tick, 250); setTimeout(() => { if (![1, 3].includes(yt.getPlayerState())) quietStart(); }, 1500); },
      onAutoplayBlocked: quietStart,
      onStateChange: (e) => { if (e.data === 1) { played = true; if (!quiet) { quiet = true; const off = () => yt.unloadModule?.('captions'); off(); setTimeout(off, 900); } } tick(); },
      onError: (e) => say({ error: e.data }),
    },
  });
};
addEventListener('message', (e) => {
  if (e.origin !== location.origin || e.data?.tuber !== 'float-cmd' || !yt?.playVideo) return;
  const { cmd, a, b } = e.data;
  if (cmd === 'sound') { silent = false; yt.unMute(); yt.playVideo(); say({ silent: false }); return; }
  if (silent && (cmd === 'unMute' || cmd === 'setVolume')) return; // chưa có cú bấm trong cửa sổ: mở tiếng lúc này làm video dừng
  if (cmd === 'loadVideoById') quiet = false;
  if (['playVideo', 'pauseVideo', 'seekTo', 'loadVideoById', 'mute', 'unMute', 'setVolume', 'setPlaybackRate', 'loadModule', 'unloadModule'].includes(cmd)) yt[cmd](a, b);
});
const s = document.createElement('script');
s.src = 'https://www.youtube.com/iframe_api';
document.head.append(s);
