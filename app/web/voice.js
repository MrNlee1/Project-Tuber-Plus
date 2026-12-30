// Tìm bằng giọng nói: dùng bộ nhận giọng có sẵn của trình duyệt (Chrome gửi tiếng nói tới Google, Safari tới Apple). Ứng dụng không thu hay lưu âm thanh.
window.tuberVoice = {
  now: null,
  ok: () => !!(window.SpeechRecognition || window.webkitSpeechRecognition),
  start(lang, onText, onEnd) {
    this.stop();
    const r = new (window.SpeechRecognition || window.webkitSpeechRecognition)();
    let text = '', error = '', done = false;
    const end = () => { if (done) return; done = true; if (this.now === r) this.now = null; onEnd(text, error); };
    r.lang = lang; r.interimResults = true; r.maxAlternatives = 1; r.continuous = false;
    r.onresult = (e) => { text = [...e.results].map((x) => x[0].transcript).join('').trim(); onText(text); };
    r.onerror = (e) => { error = e.error || 'error'; };
    r.onend = end;
    this.now = r;
    try { r.start(); } catch (e) { error = 'error'; end(); }
  },
  // Dừng nghe: phần đã nghe được vẫn trả về qua onEnd.
  stop() { try { this.now?.stop(); } catch {} },
  cancel() { const r = this.now; this.now = null; if (r) { r.onend = r.onresult = r.onerror = null; try { r.abort(); } catch {} } },
};
