// Plays music mode in the browser: notes with echo and reverb, drum beats, and an arpeggio that keeps time.
(() => {
  "use strict";
  // Two bars of 16 steps. Each row is one sound, each digit how hard it hits.
  const BEATS = [
    { id: "off", name: "Off", icon: "🔇", tempo: 120, swing: 0, kit: "club", sounds: [], rows: [] },
    { id: "chill", name: "Chill", icon: "☕", tempo: 80, swing: 0.16, kit: "lofi", sounds: [0, 1, 2, 3],
      rows: ["9......7..8.....9......7..85....", "....9.......9.......9.......9..3", "6.4.6.4.6.4.6.4.6.4.6.4.6.4.6.44", "4..............................."] },
    { id: "hiphop", name: "Hip-Hop", icon: "🧢", tempo: 92, swing: 0.12, kit: "808", sounds: [1, 2, 4, 5],
      rows: ["9..6....8.9.....9..6....8.9..5..", "....9.......9.......9.......9...", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.66", "..............................4."] },
    { id: "trap", name: "Trap", icon: "🔥", tempo: 140, swing: 0, kit: "808", sounds: [0, 2, 4, 5, 3],
      rows: ["9.....7...8.....9..7......8..7..", "........9...............9.......", "6.6.6.6.6.666.6.6.6.6.6.66666.6.", "..............5.................", "........5...............5......."] },
    { id: "house", name: "House", icon: "💿", tempo: 124, swing: 0.03, kit: "club", sounds: [0, 1, 4, 5, 6],
      rows: ["9...9...9...9...9...9...9...9.4.", "....8.......8.......8.......8...", "4..34..34..34..34..34..34..34.34", "..7...7...7...7...7...7...7...7.", "3222322232223222322232223222322."] },
    { id: "dnb", name: "Drum & Bass", icon: "⚡", tempo: 172, swing: 0, kit: "club", sounds: [0, 2, 4, 7],
      rows: ["9.........8.....9.........8..6..", "....9.......9.......9..3....9...", "6.5.6.5.6.5.6.5.6.5.6.5.6.5.6.55", "4...4...4...4...4...4...4...4..."] },
    { id: "rock", name: "Rock", icon: "🤘", tempo: 112, swing: 0, kit: "club", sounds: [0, 2, 4, 11],
      rows: ["9.......9.9.....9.....7.9.9.....", "....9.......9.......9.......9.66", "7.5.7.5.7.5.7.5.7.5.7.5.7.5.7...", "6..............................."] },
    { id: "latin", name: "Latin", icon: "🌅", tempo: 96, swing: 0, kit: "club", sounds: [0, 2, 6, 8, 9],
      rows: ["9...9...9...9...9...9...9...9...", "...7..7....7..7....7..7....7..7.", "4.3.4.3.4.3.4.3.4.3.4.3.4.3.4.3.", "......5.......5.......5...5...5.", "..............................44"] },
    { id: "techno", name: "Techno", icon: "📡", tempo: 132, swing: 0, kit: "club", sounds: [0, 1, 4, 5, 10],
      rows: ["9...9...9...9...9...9...9...9.5.", "....7.......7.......7.......7.6.", "3535353535353535353535353535355.", "..8...8...8...8...8...8...8...8.", "4..4..4..4..4..44..4..4..4..4..4"] },
    { id: "disco", name: "Disco", icon: "🕺", tempo: 118, swing: 0, kit: "club", sounds: [0, 2, 4, 5, 8],
      rows: ["9...9...9...9...9...9...9...9...", "....8.......8.......8.......8.66", "5.5.5.5.5.5.5.5.5.5.5.5.5.5.5.5.", "..7...7...7...7...7...7...7...7.", "...4..4...4.4......4..4...4.4..."] },
    { id: "funk", name: "Funk", icon: "😎", tempo: 104, swing: 0.08, kit: "club", sounds: [0, 2, 4, 5, 10],
      rows: ["9..7..9...6.9...9..7..9...6..7..", "....9..3.3..9.......9..3.3..9..4", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6...", "..............................6.", "....4.......4.......4.......4..."] },
    { id: "breaks", name: "Breakbeat", icon: "🌪️", tempo: 136, swing: 0, kit: "club", sounds: [0, 2, 4, 7, 11],
      rows: ["9.9.......99....9.9.......9.....", "....9..3.3..9..3....9..3.3....9.", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.", "4...4...4...4...4...4...4...4...", "5..............................."] },  ];
  // A few notes to show off each sound: [when, which sound, how long]
  const RIFFS = {
    "808": [[0, 0, 0.1], [0, 4, 0.1], [0.2, 4, 0.1], [0.4, 2, 0.1], [0.6, 4, 0.1], [0.7, 1, 0.1], [0.8, 5, 0.1], [1, 3, 0.1], [1.2, 10, 0.1], [1.35, 9, 0.1], [1.5, 8, 0.1]],
    "acid": [[0, 0, 0.12], [0.16, 0, 0.12], [0.32, 5, 0.3], [0.64, 0, 0.12], [0.8, 3, 0.12], [0.96, 8, 0.9]],
    "arcade": [[0, 8, 0.1], [0.35, 9, 0.1], [0.6, 0, 0.1], [0.7, 2, 0.1], [0.8, 4, 0.1], [0.9, 5, 0.1], [1.1, 11, 0.1]],
    "bells": [[0, 0, 0.9], [0.13, 3, 0.9], [0.26, 5, 0.9], [0.39, 7, 0.9], [0.52, 8, 0.9], [0.65, 10, 0.9]],
    "choir": [[0, 0, 2.6], [0.25, 5, 2.3], [0.5, 7, 2], [0.75, 9, 1.8]],
    "chords": [[0, 0, 0.55], [0.6, 1, 0.55], [1.2, 2, 0.55], [1.8, 3, 1]],
    "club": [[0, 0, 0.1], [0.12, 4, 0.1], [0.24, 5, 0.1], [0.48, 0, 0.1], [0.48, 1, 0.1], [0.72, 5, 0.1], [0.96, 0, 0.1], [0.96, 3, 0.1], [1.2, 5, 0.1], [1.44, 1, 0.1], [1.44, 11, 0.1]],
    "flute": [[0, 5, 0.16], [0.17, 7, 0.16], [0.34, 8, 0.16], [0.51, 10, 0.16], [0.68, 9, 0.16], [0.85, 8, 0.16], [1.02, 7, 0.16], [1.19, 5, 0.16]],
    "guitar": [[0, 0, 0.35], [0.4, 1, 0.18], [0.6, 2, 0.5], [1.15, 1, 0.18], [1.35, 0, 0.8]],
    "harp": [[0, 0, 1.4], [0.075, 2, 1.4], [0.15, 4, 1.4], [0.225, 5, 1.4], [0.3, 7, 1.4], [0.375, 9, 1.4], [0.45, 10, 1.4], [0.525, 12, 1.4], [0.6, 14, 1.4]],
    "keys": [[0, 0, 0.9], [0.13, 3, 0.9], [0.26, 5, 0.9], [0.39, 7, 0.9], [0.52, 8, 0.9], [0.65, 10, 0.9]],
    "lofi": [[0, 0, 0.1], [0, 4, 1.2], [0, 8, 0.5], [0.35, 2, 0.1], [0.7, 1, 0.1], [0.7, 13, 0.3], [1.05, 2, 0.1], [1.4, 0, 0.1], [1.4, 5, 1.2], [1.4, 9, 0.5], [1.75, 14, 0.3], [2.1, 1, 0.1]],
    "marimba": [[0, 5, 0.2], [0.13, 7, 0.2], [0.26, 8, 0.2], [0.39, 5, 0.2], [0.52, 10, 0.2], [0.65, 8, 0.2], [0.78, 7, 0.2], [0.91, 5, 0.2]],
    "neon": [[0, 0, 0.16], [0.12, 5, 0.16], [0.24, 7, 0.16], [0.36, 8, 0.16], [0.48, 10, 0.16], [0.6, 8, 0.16], [0.72, 11, 0.16], [0.84, 12, 0.16]],
    "organ": [[0, 0, 0.5], [0, 5, 0.5], [0, 7, 0.5], [0, 8, 0.5], [0.6, 4, 0.5], [0.6, 5, 0.5], [0.6, 7, 0.5], [0.6, 9, 0.5], [1.2, 3, 1], [1.2, 6, 1], [1.2, 8, 1], [1.2, 11, 1]],
    "scifi": [[0, 0, 0.1], [0.25, 0, 0.1], [0.5, 1, 0.1], [0.8, 8, 0.1], [1.7, 3, 0.1]],
    "space": [[0, 0, 2.6], [0.25, 5, 2.3], [0.5, 7, 2], [0.75, 9, 1.8]],
    "steel": [[0, 5, 0.2], [0.13, 7, 0.2], [0.26, 8, 0.2], [0.39, 5, 0.2], [0.52, 10, 0.2], [0.65, 8, 0.2], [0.78, 7, 0.2], [0.91, 5, 0.2]],
    "strings": [[0, 0, 2.6], [0.25, 5, 2.3], [0.5, 7, 2], [0.75, 9, 1.8]],
    "taiko": [[0, 0, 0.1], [0.3, 0, 0.1], [0.45, 3, 0.1], [0.6, 4, 0.1], [0.75, 3, 0.1], [0.9, 0, 0.1], [1.05, 5, 0.1], [1.2, 5, 0.1], [1.35, 4, 0.1], [1.5, 12, 0.1], [1.95, 8, 0.1]],  };
  const { exp, pow, min, max, floor, log10 } = Math;

  class Player {
    choice = { kit: "neon", beat: "off", tempo: 120, arp: false };
    onbeat = () => {}; onhit = () => {};                                     // called when it is heard, for the lights
    volume = 0.75; cache = new Map(); voices = []; held = []; step = 0; next = 0; at = 0;

    build(context) {
      const c = this.ctx = context || new AudioContext({ latencyHint: "interactive" }), gain = (v, to) => { const g = c.createGain(); g.gain.value = v; if (to) g.connect(to); return g; };
      this.out = gain(0, c.destination);
      this.limiter = new DynamicsCompressorNode(c, { threshold: -4, knee: 3, ratio: 20, attack: 0.001, release: 0.16 }); this.limiter.connect(this.out);
      this.ears = new AnalyserNode(c, { fftSize: 1024, smoothingTimeConstant: 0.55 }); this.limiter.connect(this.ears);
      this.drums = gain(1, this.limiter); this.keys = gain(1, this.limiter);
      // Echo: left, then right, then left again, a little duller each time.
      const wet = this.echo = gain(0), merge = c.createChannelMerger(2), delay = () => new DelayNode(c, { maxDelayTime: 2, delayTime: 0.3 }), dull = () => new BiquadFilterNode(c, { type: "lowpass", frequency: 3900, Q: 0 });
      const mono = new GainNode(c, { gain: 0.7, channelCount: 1, channelCountMode: "explicit" }), a = delay(), b = delay(), fa = dull(), fb = dull();
      this.keys.connect(mono); mono.connect(a); a.connect(fa); fa.connect(gain(0.8, b)); b.connect(fb); fb.connect(gain(0.42, a));
      a.connect(merge, 0, 0); b.connect(merge, 0, 1); merge.connect(wet); wet.connect(this.limiter); this.delays = [a, b];
      // Reverb
      this.room = new ConvolverNode(c); this.roomGain = gain(0, this.limiter); this.keys.connect(this.room); wet.connect(this.room); this.room.connect(this.roomGain);
    }
    hall(seconds) {
      const c = this.ctx, n = floor(seconds * c.sampleRate), b = c.createBuffer(2, n, c.sampleRate);
      for (let ch = 0; ch < 2; ch++) { const d = b.getChannelData(ch); let low = 0; for (let i = 0; i < n; i++) { const t = i / n; low += (Math.random() * 2 - 1 - low) * (0.75 - 0.55 * t); d[i] = low * pow(10, -3 * t) * min(1, i / 400); } }
      return b;
    }

    async start() { if (!this.ctx) { this.build(); this.apply(true); } if (this.ctx.state !== "running") await this.ctx.resume(); this.run(); }
    stop() { clearInterval(this.timer); this.timer = null; for (const v of this.voices) this.let(v, 0.05); this.held = []; setTimeout(() => { if (!this.timer) this.ctx?.suspend(); }, 400); }
    setVolume(v) { this.volume = v; this.out?.gain.setTargetAtTime(v * v, this.ctx.currentTime, 0.02); }

    use(choice) { const old = this.choice; this.choice = { ...old, ...choice }; if (this.ctx) this.apply(old.kit !== this.choice.kit); }
    apply(newKit) {
      const kit = Sounds.named(this.choice.kit), t = this.ctx.currentTime, timed = this.choice.beat !== "off" || this.choice.arp;
      this.out.gain.setTargetAtTime(this.volume * this.volume, t, 0.02);
      this.echo.gain.setTargetAtTime(kit.echo / 100 * 2.1, t + 0.05, 0.03);
      const wait = min(1.9, timed ? 45 / this.choice.tempo : kit.echoTime); if (this.wait !== wait) { this.wait = wait; for (const d of this.delays) d.delayTime.setValueAtTime(wait, t + 0.04); }
      if (newKit) { this.room.buffer = this.hall(0.9 + 2.6 * kit.reverb / 100); this.roomGain.gain.setTargetAtTime(kit.reverb / 100 * 2.8, t, 0.03); this.prepare(kit); }
      const beat = BEATS.find(b => b.id === this.choice.beat); if (beat?.rows.length) this.prepare(Sounds.named(beat.kit), beat.sounds);
      if (this.timer) this.run();
    }
    // Makes a kit's sounds a few at a time, so the page never freezes. A key that can't wait gets its sound at once.
    async prepare(kit, only) { for (const n of only || [5, 9, 6, 10, 4, 8, 7, 11, 0, 1, 2, 3, 12, 13, 14, 15]) { this.sound(kit, n); await new Promise(r => setTimeout(r, 4)); if (!only && this.choice.kit !== kit.id) return; } }
    sound(kit, n) {
      let k = this.cache.get(kit.id);
      if (k) this.cache.delete(kit.id); else k = [];
      this.cache.set(kit.id, k); if (this.cache.size > 5) this.cache.delete(this.cache.keys().next().value);
      if (!k[n]) { const s = Sounds.render(kit, n, this.ctx.sampleRate), b = this.ctx.createBuffer(2, s.l.length, this.ctx.sampleRate); b.copyToChannel(s.l, 0); b.copyToChannel(s.r, 1); k[n] = b; }
      return k[n];
    }

    play(id, kit, n, level, out, when) {
      const c = this.ctx, start = max(when || 0, c.currentTime), source = new AudioBufferSourceNode(c, { buffer: this.sound(kit, n) }), gain = new GainNode(c, { gain: level });
      for (const v of this.voices) if (v.id === id || kit.chokes && v.kit === kit && v.out === out && n === kit.chokes[0] && v.n === kit.chokes[1]) this.let(v, 0.035, start);      // the same key again, or a hat that shuts
      source.connect(gain); gain.connect(out); source.start(start);
      const voice = { id, kit, n, out, source, gain, level, start }; this.voices.push(voice);
      source.onended = () => { this.voices = this.voices.filter(v => v !== voice); gain.disconnect(); };
      if (this.voices.length > 40) this.let(this.voices[0], 0.03);
    }
    let(v, seconds, when = this.ctx.currentTime) { if (v.gone) return; v.gone = true; v.gain.gain.setValueAtTime(v.level, when); v.gain.gain.setTargetAtTime(0, when, seconds / 6.9); try { v.source.stop(when + seconds * 1.3); } catch { /* it has ended */ } }

    key(i, down) {
      if (!this.ctx) return;
      const kit = Sounds.named(this.choice.kit);
      if (down) {
        if (!this.held.includes(i)) this.held.push(i);
        if (this.choice.arp && this.choice.beat === "off" && this.held.length === 1) { this.step = 0; this.at = 0; this.next = this.ctx.currentTime + 30 / this.choice.tempo; }
        this.play(i, kit, Sounds.noteOf(i), 0.5, this.keys);
      } else {
        this.held = this.held.filter(k => k !== i);
        if (kit.release) for (const v of this.voices) if (v.id === i) this.let(v, kit.release);
      }
    }
    quiet() { this.held = []; for (const v of this.voices) if (v.out === this.keys) this.let(v, 0.1); }

    // The clock: it plans a tenth of a second ahead, so beats stay exact however busy the page is.
    run() {
      const on = this.choice.beat !== "off" || this.choice.arp;
      if (on && !this.timer) { this.step = 0; this.next = this.ctx.currentTime + 0.06; }
      clearInterval(this.timer); this.timer = setInterval(() => on && this.plan(), 25);
    }
    plan() {
      const c = this.ctx, { tempo, arp } = this.choice, beat = BEATS.find(b => b.id === this.choice.beat), kit = Sounds.named(beat.kit);
      if (this.next < c.currentTime - 0.3) this.next = c.currentTime + 0.05;                       // the computer slept: don't catch up
      while (this.next < c.currentTime + 0.1) {
        const s = this.step, when = this.next, soon = f => setTimeout(f, max(0, (when - c.currentTime) * 1000));
        beat.rows.forEach((row, i) => { const v = +row[s] || 0; if (v) this.play("beat" + i, kit, beat.sounds[i], v / 9 * 0.55, this.drums, when); });
        if (beat.rows.length && s % 4 === 0) soon(this.onbeat);
        if (arp && this.held.length && s % (tempo > 110 ? 2 : 1) === 0) { const k = this.held[this.at = (this.at + 1) % this.held.length]; this.play(k, Sounds.named(this.choice.kit), Sounds.noteOf(k), 0.5, this.keys, when); soon(() => this.onhit(k)); }
        this.step = (s + 1) % 32; this.next += 15 / tempo * (s % 2 ? 1 - beat.swing : 1 + beat.swing);
      }
    }
    // How loud four bands are, 0-255, for the Equalizer show.
    levels() {
      if (!this.ears) return [0, 0, 0, 0];
      const d = this.bins ||= new Float32Array(this.ears.frequencyBinCount), hz = this.ctx.sampleRate / this.ears.fftSize; this.ears.getFloatFrequencyData(d);
      return [[30, 140, 0], [140, 520, 4], [520, 2400, 12], [2400, 12000, 22]].map(([a, b, lift]) => { let top = -200; for (let i = max(1, floor(a / hz)); i <= b / hz; i++) top = max(top, d[i]); return max(0, min(255, floor((top + lift + 62) * 255 / 44))); });
    }
  }
  Player.BEATS = BEATS; Player.RIFFS = RIFFS;
  globalThis.Player = Player;
})();
