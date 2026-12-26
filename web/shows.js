// Music mode's light shows, as drawn on screen. The same steps as device/shows.py, so change both together.
(() => {
  "use strict";
  const RING = [0, 1, 2, 3, 7, 11, 15, 14, 13, 12, 8, 4], CORE = [5, 6, 10, 9], PATH = [0, 1, 2, 3, 7, 6, 5, 9, 10, 11, 15, 14, 13, 12, 8, 4];
  const VIVID = [[255, 0, 30], [255, 70, 0], [255, 170, 0], [120, 255, 0], [0, 255, 50], [0, 255, 190], [0, 140, 255], [30, 30, 255], [130, 0, 255], [255, 0, 200]];
  const WHITE = [255, 255, 255], { floor, max, min, abs } = Math;
  const NEAR = Array.from({ length: 16 }, (_, p) => Array.from({ length: 16 }, (_, i) => floor(32 * Math.hypot(p % 4 - i % 4, (p >> 2) - (i >> 2)))));
  const WAVE = Array.from({ length: 64 }, (_, n) => floor(127.5 + 127.5 * Math.sin(n * Math.PI / 32)));
  const KEEP = { shockwave: 172, fireworks: 222, lasers: 190, flood: 247, vortex: 140, disco: 256, equalizer: 200, rain: 205, comet: 205, flip: 256, snake: 150, aurora: 240 };
  const LIST = [["shockwave", "Shockwave"], ["fireworks", "Fireworks"], ["lasers", "Lasers"], ["flood", "Flood"], ["vortex", "Vortex"], ["disco", "Disco"],
    ["equalizer", "Equalizer"], ["aurora", "Aurora"], ["rain", "Rain"], ["comet", "Comet"], ["flip", "Flip"], ["snake", "Snake"]];
  const chance = n => floor(Math.random() * n), pick = () => VIVID[chance(VIVID.length)];
  const zeros = n => new Array(n).fill(0);

  class Show {
    constructor(name, colours) {
      this.r = zeros(16); this.g = zeros(16); this.b = zeros(16);
      this.bars = zeros(4); this.tops = zeros(4); this.levels = zeros(4);
      this.pulse = this.spin = this.energy = this.changed = this.last = 0;
      this.down = new Set(); this.out = Array.from({ length: 16 }, () => [0, 0, 0]);
      this.set(name, colours);
    }
    set(name, colours) {
      this.name = KEEP[name] ? name : "shockwave"; this.colours = colours; this.rest = colours.map(c => c); this.waves = []; this.pops = [];
    }
    press(i, now = Show.now()) {
      const n = this.name;
      this.r[i] = this.g[i] = this.b[i] = 255;
      this.energy = min(255, this.energy + 90);
      if (n === "fireworks") {
        const spots = [...Array(16).keys()].filter(k => k !== i).map(k => [NEAR[i][k] + chance(41), k]).sort((a, b) => a[0] - b[0] || a[1] - b[1]).slice(0, 11);
        spots.forEach((s, k) => this.pops.push([now + 50 + k * 42 + chance(31), s[1], k % 4 === 3 ? WHITE : pick()]));
        this.pops = this.pops.sort((a, b) => a[0] - b[0]).slice(-50);
      } else if (n === "disco") this.shuffle(16);
      else if (n === "flip") this.spin++;
      else if (n === "lasers") {
        const line = [];
        for (let k = 0; k < 16; k++) {
          const x = abs(k % 4 - i % 4), y = abs((k >> 2) - (i >> 2));
          if (k !== i && (this.spin & 1 ? x === y : x === 0 || y === 0)) line.push([max(x, y) * 45, k]);
        }
        this.spin++;
        this.waves.push({ key: i, start: now, colour: this.colours[i], line });
      } else if (["comet", "rain", "shockwave", "flood", "aurora"].includes(n)) {
        this.waves.push({ key: i, start: now, colour: this.colours[i], done: 1 << i });
        if (n === "flood") this.rest[i] = this.colours[i];
      }
      if (this.waves.length > 8) this.waves.shift();
    }
    beat() {
      this.pulse = 255;
      if (this.name === "vortex" || this.name === "snake") this.energy = min(255, this.energy + 45);
      if (this.name === "disco") this.shuffle(8);
      if (this.name === "flip") this.spin++;
    }
    shuffle(n) { while (n--) this.rest[chance(16)] = pick(); }

    // The 16 colours to show now. It moves on in steps of 25 ms, like the pad.
    colorsAt(now = Show.now()) {
      if (now - this.last > 400 || now < this.last) this.last = now - 25;
      while (now - this.last >= 25) { this.last += 25; this.step(this.last); }
      return this.out;
    }
    light(i, c, k) { this.r[i] = max(this.r[i], c[0] * k >> 8); this.g[i] = max(this.g[i], c[1] * k >> 8); this.b[i] = max(this.b[i], c[2] * k >> 8); }
    put(i, c, k = 256) { this.r[i] = c[0] * k >> 8; this.g[i] = c[1] * k >> 8; this.b[i] = c[2] * k >> 8; }
    towards(i, c, power, speed) {
      this.r[i] += ((c[0] * power >> 8) - this.r[i]) * speed >> 8; this.g[i] += ((c[1] * power >> 8) - this.g[i]) * speed >> 8; this.b[i] += ((c[2] * power >> 8) - this.b[i]) * speed >> 8;
    }
    step(now) {
      const { r, g, b } = this, keep = KEEP[this.name];
      if (keep < 256) for (let i = 0; i < 16; i++) { r[i] = r[i] * keep >> 8; g[i] = g[i] * keep >> 8; b[i] = b[i] * keep >> 8; }
      this.pulse = this.pulse * 220 >> 8;
      this.energy = this.energy * 250 >> 8;
      const glow = this[this.name](now) + (this.pulse >> 2);
      for (let i = 0; i < 16; i++) {
        const on = this.down.has(i), k = on ? 200 : glow, more = on ? 60 : 0, c = this.rest[i];
        this.out[i] = [min(255, r[i] + (c[0] * k >> 8) + more), min(255, g[i] + (c[1] * k >> 8) + more), min(255, b[i] + (c[2] * k >> 8) + more)];
      }
    }
    spread(now, slow, life) {
      for (const w of this.waves) {
        const age = now - w.start, front = age >> slow, power = 255 - floor(age * 255 / life);
        if (power > 0 && age >= 0) for (let i = 0; i < 16; i++) { const gap = abs(NEAR[w.key][i] - front); if (gap < 32) this.light(i, w.colour, (32 - gap) * power >> 5); }
      }
      this.waves = this.waves.filter(w => now - w.start <= life);
    }

    // Each show adds its light and says how strongly the keys glow at rest.
    shockwave(now) { this.spread(now, 2, 700); return 16; }
    fireworks(now) { while (this.pops.length && this.pops[0][0] <= now) { const [, i, c] = this.pops.shift(); this.put(i, c); } return 8; }
    lasers(now) {
      for (const w of this.waves) {
        const age = now - w.start, k = age < 240 ? 256 : 130 + (WAVE[floor(now / 9) & 63] >> 2);
        if (age < 240 || this.down.has(w.key)) for (const [at, i] of w.line) if (at <= age) this.put(i, w.colour, k);
      }
      this.waves = this.waves.filter(w => now - w.start < 240 || this.down.has(w.key));
      return 10;
    }
    flood(now) {
      for (const w of this.waves) {
        const front = (now - w.start) * 9 >> 5;
        for (let i = 0; i < 16; i++) if (!(w.done >> i & 1) && NEAR[w.key][i] <= front) { w.done |= 1 << i; this.put(i, w.colour); this.rest[i] = w.colour; }
      }
      this.waves = this.waves.filter(w => w.done !== 0xFFFF);
      return 26;
    }
    vortex() {
      const c = this.colours, spin = this.spin = this.spin + 5 + (this.energy >> 3) & 1023, power = 80 + (this.energy * 175 >> 8);
      for (const [keys, turn, step, arms] of [[RING, spin, 85, [c[12], c[3]]], [CORE, 1023 - spin, 256, [c[6], c[9]]]]) {
        for (let n = 0; n < keys.length; n++) {
          const at = n * step + turn & 1023;
          let k = 255 - (at >> 1 & 255);
          k = ((k * k >> 8) * k >> 8) * power >> 8;
          this.light(keys[(keys.length - n) % keys.length], arms[at >> 9], k);
        }
      }
      return 6;
    }
    disco(now) {
      if (now - this.changed > 700 || now < this.changed) { this.changed = now; this.shuffle(4); }
      const power = 90 + (this.energy * 165 >> 8);
      for (let i = 0; i < 16; i++) this.towards(i, this.rest[i], power, 80);
      return 0;
    }
    equalizer() {
      for (let col = 0; col < 4; col++) {
        const v = this.bars[col] = max(this.levels[col], this.bars[col] - 12), top = this.tops[col] = max(v, this.tops[col] - 4);
        for (let row = 0; row < 4; row++) { const k = min(255, (v - row * 64) * 4), i = 12 - row * 4 + col; if (k > 0) this.light(i, this.colours[i], k); }
        if (top > 20) this.light(12 - (min(top, 255) >> 6) * 4 + col, WHITE, 121);
      }
      return 6;
    }
    aurora(now) {
      this.spread(now, 3, 1400);
      const a = this.colours[12], c = this.colours[3], t = now >> 5;
      for (let i = 0; i < 16; i++) {
        const x = i & 3, y = i >> 2, k = WAVE[x * 11 + y * 5 + t & 63] * WAVE[x * 7 - y * 13 - (t >> 1) & 63] >> 8, m = WAVE[y * 9 - x * 5 + (t >> 1) & 63];
        this.rest[i] = [0, 1, 2].map(p => (a[p] * m + c[p] * (255 - m) >> 8) * k >> 8);
      }
      return 200;
    }
    rain(now) {
      for (const w of this.waves) for (const [across, wait] of [[0, 0], [1, 120], [3, 240], [2, 360]]) {       // a drop falls down each column, one after another
        const t = now - w.start - wait;
        if (t >= 0 && t < 360) this.put(floor(t / 90) * 4 + (w.key + across & 3), w.colour);
      }
      if (this.waves.length && now - this.waves[0].start > 720) this.waves.shift();
      return 10;
    }
    comet(now) {
      for (const w of this.waves) {
        const step = floor((now - w.start) / 45), home = RING.includes(w.key) ? RING.indexOf(w.key) : CORE.indexOf(w.key) * 3 + 1;
        if (step < 6) for (const at of [home + step, home - step]) this.put(RING[(at + 12) % 12], w.colour);     // two sparks race round the edge, one each way
        else if (step < 9) for (const at of [5, 6, 7]) this.put(RING[(home + at) % 12], WHITE);                  // and crash on the far side
      }
      if (this.waves.length && now - this.waves[0].start > 400) this.waves.shift();
      return 12;
    }
    flip() {
      const power = 110 + (this.energy * 145 >> 8);
      for (let i = 0; i < 16; i++) this.towards(i, this.colours[i % 4 + (i >> 2) + this.spin & 1 ? 12 : 3], power, 100);       // a checkerboard that swaps its two colours
      return 0;
    }
    snake() {
      const spin = this.spin = this.spin + 3 + (this.energy >> 4) & 511, size = 3 + (this.energy >> 5);          // it gets longer and faster the more you play
      for (let n = 0; n < size; n++) { const i = PATH[(spin >> 5) - n & 15]; this.light(i, n ? this.colours[i] : WHITE, 255 - floor(n * 200 / size)); }
      return 5;
    }
  }
  Show.LIST = LIST;
  Show.now = () => floor(performance.now());
  globalThis.Show = Show;
})();
