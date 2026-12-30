// Cửa sổ nổi luôn ở trên cho video YouTube, để xem tiếp khi sang tab hay ứng dụng khác (Document Picture-in-Picture).
// Trình duyệt chỉ cho mở khi người dùng bấm nút.
window.tuberFloat = {
  get ok() { return 'documentPictureInPicture' in window; },
  async open(id, t, onMessage, onClose) {
    const w = await documentPictureInPicture.requestWindow({ width: 480, height: 270 });
    w.document.body.style.cssText = 'margin:0;background:#000;overflow:hidden';
    w.document.title = 'TuBer Plus';
    const f = w.document.createElement('iframe');
    f.src = new URL(`float.html?v=${encodeURIComponent(id)}&t=${Math.floor(t)}`, document.baseURI).href;
    f.allow = 'autoplay; encrypted-media; fullscreen';
    f.style.cssText = 'border:0;width:100vw;height:100vh;display:block';
    this.frame = f;
    w.addEventListener('message', (e) => { if (e.origin === location.origin && e.source === f.contentWindow && e.data?.tuber === 'float') onMessage(JSON.stringify(e.data)); });
    w.addEventListener('pagehide', () => { if (this.frame === f) this.frame = null; onClose(); });
    w.document.body.append(f);
  },
  send(cmd, a, b) { this.frame?.contentWindow?.postMessage({ tuber: 'float-cmd', cmd, a, b }, location.origin); },
  close() { window.documentPictureInPicture?.window?.close(); },
};
