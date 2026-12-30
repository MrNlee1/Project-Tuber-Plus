// Cài web như một ứng dụng: giữ lại lời mời cài của trình duyệt để hiện khi người dùng bấm nút.
window.tuberInstall = {
  ask: null, done: false, change: null,
  get standalone() { return this.done || matchMedia('(display-mode: standalone)').matches || navigator.standalone === true; },
  get ready() { return !!this.ask; },
  /** 'app': trình duyệt trong Zalo, Facebook..., không cài được; 'ios'; 'android'; 'desktop'. */
  get kind() {
    const u = navigator.userAgent;
    if (/Zalo|FBAN|FBAV|FB_IAB|Instagram|Line\/|MicroMessenger|TikTok|; wv\)/i.test(u)) return 'app';
    if (/iPhone|iPad|iPod/.test(u) || /Macintosh/.test(u) && navigator.maxTouchPoints > 1) return 'ios';
    return /Android/.test(u) ? 'android' : 'desktop';
  },
  async run() { const a = this.ask; if (!a) return false; this.ask = null; a.prompt(); const ok = (await a.userChoice).outcome === 'accepted'; if (ok) this.done = true; this.change?.(); return ok; },
};
addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); tuberInstall.ask = e; tuberInstall.change?.(); });
addEventListener('appinstalled', () => { tuberInstall.ask = null; tuberInstall.done = true; tuberInstall.change?.(); });
