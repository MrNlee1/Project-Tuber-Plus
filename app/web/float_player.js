// Chạy trong cửa sổ nổi: trình phát nhúng chính thức của YouTube, đủ điều khiển và quảng cáo của YouTube, không phủ gì lên trên.
const say = (o) => parent.postMessage({ tuber: 'float', ...o }, location.origin);
const q = new URLSearchParams(location.search);
let yt, quiet = false; // tắt phụ đề tự bật một lần cho mỗi video, giống khung trong trang
const tick = () => { if (yt?.getPlayerState) say({ state: yt.getPlayerState(), t: yt.getCurrentTime() || 0, d: yt.getDuration() || 0, title: yt.getVideoData?.().title ?? '', id: yt.getVideoData?.().video_id ?? '' }); };
window.onYouTubeIframeAPIReady = () => {
  yt = new YT.Player('p', {
    width: '100%', height: '100%', videoId: q.get('v'),
    playerVars: { autoplay: 1, playsinline: 1, hl: 'vi', start: Math.floor(Number(q.get('t')) || 0), origin: location.origin },
    events: { onReady: (e) => { e.target.playVideo(); setInterval(tick, 250); }, onStateChange: (e) => { if (e.data === 1 && !quiet) { quiet = true; const off = () => yt.unloadModule?.('captions'); off(); setTimeout(off, 900); } tick(); }, onError: (e) => say({ error: e.data }) },
  });
};
addEventListener('message', (e) => {
  if (e.origin !== location.origin || e.data?.tuber !== 'float-cmd' || !yt?.playVideo) return;
  const { cmd, a, b } = e.data;
  if (cmd === 'loadVideoById') quiet = false;
  if (['playVideo', 'pauseVideo', 'seekTo', 'loadVideoById', 'mute', 'unMute', 'setVolume', 'setPlaybackRate'].includes(cmd)) yt[cmd](a, b);
});
const s = document.createElement('script');
s.src = 'https://www.youtube.com/iframe_api';
document.head.append(s);
