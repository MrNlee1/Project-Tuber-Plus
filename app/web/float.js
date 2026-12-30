// Cửa sổ nổi luôn ở trên cho video YouTube, để xem tiếp khi sang tab hay ứng dụng khác (Document Picture-in-Picture).
// Trình duyệt chỉ cho mở khi người dùng bấm nút. Cú bấm đó không được tính cho cửa sổ mới, nên có lúc cửa sổ chỉ được tự phát khi tắt tiếng;
// khi đó hiện một thanh dưới khung hình, bấm vào thanh là có tiếng.
window.tuberFloat = {
  get ok() { return 'documentPictureInPicture' in window; },
  async open(id, t, muted, onMessage, onClose) {
    const w = await documentPictureInPicture.requestWindow({ width: 480, height: 270 });
    w.document.body.style.cssText = 'margin:0;height:100vh;display:flex;flex-direction:column;background:#000;overflow:hidden';
    w.document.title = 'TuBer Plus';
    const f = w.document.createElement('iframe'), bar = w.document.createElement('button');
    f.src = new URL(`float.html?v=${encodeURIComponent(id)}&t=${Math.floor(t)}${muted ? '&m=1' : ''}`, document.baseURI).href;
    f.allow = 'autoplay; encrypted-media; fullscreen';
    f.style.cssText = 'border:0;width:100%;flex:1;min-height:0;display:block';
    bar.textContent = '🔇 Bấm vào đây để bật tiếng';
    bar.style.cssText = 'display:none;border:0;padding:9px;background:#19c6b0;color:#00201c;font:600 14px Roboto,Segoe UI,sans-serif;cursor:pointer';
    this.frame = f;
    const sound = () => { if (bar.style.display !== 'none') this.send('sound'); };
    w.addEventListener('click', sound); w.addEventListener('keydown', sound);
    w.addEventListener('message', (e) => {
      if (e.origin !== location.origin || e.source !== f.contentWindow || e.data?.tuber !== 'float') return;
      if ('silent' in e.data) { bar.style.display = e.data.silent ? 'block' : 'none'; return; }
      onMessage(JSON.stringify(e.data));
    });
    w.addEventListener('pagehide', () => { if (this.frame === f) this.frame = null; onClose(); });
    w.document.body.append(f, bar);
  },
  send(cmd, a, b) { this.frame?.contentWindow?.postMessage({ tuber: 'float-cmd', cmd, a, b }, location.origin); },
  close() { window.documentPictureInPicture?.window?.close(); },
  /** Phóng to chính khung YouTube trong trang; bên trong vẫn là đủ nút của YouTube. false: trình duyệt không hỗ trợ (iPhone). */
  full() {
    const f = document.querySelector('flt-platform-view iframe') ?? [...document.querySelectorAll('iframe')].find((x) => x.getBoundingClientRect().width > 100);
    const go = f?.requestFullscreen ?? f?.webkitRequestFullscreen;
    if (!go) return false;
    go.call(f)?.catch?.(() => {});
    return true;
  },
};
