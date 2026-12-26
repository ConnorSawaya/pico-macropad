// Music mode's sounds, made from scratch. The same recipes as app/Sources/SoundKits.swift, so change both together.
(() => {
  "use strict";
  const { exp, pow, sin, cos, tan, tanh, abs, min, max, floor, sqrt, PI } = Math, TAU = 2 * PI;
  const round = x => x < 0 ? -Math.round(-x) : Math.round(x);
  const many = (n, f) => Array.from({ length: n }, (_, i) => f(i));

  class Synth {
    constructor(rate, seed) {
      const m = BigInt.asUintN(64, BigInt(seed + 1) * 0x9E3779B97F4A7C15n);
      this.rate = rate; this.hi = Number(m >> 32n) | 0; this.lo = Number(m & 0xffffffffn) | 0;
    }
    // White noise, -1 to 1. It counts in 64 bits like the Mac app, so both make the very same noise.
    noise() {
      let h = this.hi, l = this.lo, a = h << 13 | l >>> 19, b = l << 13;
      h ^= a; l ^= b; b = l >>> 7 | h << 25; a = h >>> 7;
      h ^= a; l ^= b; a = h << 17 | l >>> 15; b = l << 17;
      this.hi = h ^= a; this.lo = l ^= b;
      return (h * 4294967296 + (l >>> 0)) / 9223372036854775808;
    }
    // Runs f for every sample and collects left and right.
    sound(seconds, f) {
      const n = floor(seconds * this.rate), tail = floor(0.012 * this.rate), s = { l: new Float32Array(n), r: new Float32Array(n) }, v = [0, 0];
      for (let i = 0; i < n; i++) { f(i / this.rate, v); const end = min(1, (n - i) / tail); s.l[i] = v[0] * end; s.r[i] = v[1] * end; }
      return s;
    }
    mono(seconds, f) { return this.sound(seconds, (t, v) => { v[0] = v[1] = f(t); }); }
  }
  const hz = midi => 440 * pow(2, (midi - 69) / 12);

  const edge = (t, dt) => { let x; if (t < dt) { x = t / dt; return x + x - x * x - 1; } if (t > 1 - dt) { x = (t - 1) / dt; return x * x + x + x + 1; } return 0; };
  // An oscillator that keeps its place, so its pitch can move. Saw and square are smoothed to avoid harshness.
  class Osc {
    constructor(rate, start = 0) { this.rate = rate; this.p = start % 1; this.q = 0; this.dt = 0; }
    step(f) { this.q = this.p; this.dt = min(f / this.rate, 0.45); this.p += this.dt; if (this.p >= 1) this.p -= 1; }
    sine(f, bend = 0) { this.step(f); return sin(TAU * this.q + bend); }
    saw(f) { this.step(f); return 2 * this.q - 1 - edge(this.q, this.dt); }
    square(f, width = 0.5) { this.step(f); const q = this.q; return (q < width ? 1 : -1) + edge(q, this.dt) - edge((q + 1 - width) % 1, this.dt) - (2 * width - 1); }
    triangle(f) { this.step(f); return 4 * abs(this.q - 0.5) - 1; }
  }
  // Low, band and high pass in one. Resonance 0-1.
  class Filter {
    constructor(rate) { this.rate = rate; this.a = this.b = this.low = this.band = this.high = 0; this.at = this.sharp = -1; }
    run(x, f, resonance = 0) {
      if (f !== this.at || resonance !== this.sharp) {
        const g = tan(PI * min(max(f, 10), this.rate * 0.45) / this.rate);
        this.at = f; this.sharp = resonance; this.k = 2 - 2 * min(resonance, 0.97); this.a1 = 1 / (1 + g * (g + this.k)); this.a2 = g * this.a1; this.a3 = g * this.a2;
      }
      const v3 = x - this.b, v1 = this.a1 * this.a + this.a2 * v3, v2 = this.b + this.a2 * this.a + this.a3 * v3;
      this.a = 2 * v1 - this.a; this.b = 2 * v2 - this.b; this.low = v2; this.band = v1; this.high = x - this.k * v1 - v2;
      return this;
    }
  }

  const fall = (t, speed) => exp(-max(0, t) * speed), rise = (t, seconds) => min(1, max(0, t / seconds));
  const minor = [0, 3, 5, 7, 10], major = [0, 2, 4, 7, 9], scale = (steps, root, n) => root + steps[n % 5] + 12 * floor(n / 5);      // nothing in these scales clashes
  const note = m => ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"][m % 12] + (floor(m / 12) - 1), notes = (steps, root) => many(16, n => note(scale(steps, root, n)));
  const oscs = (s, n, gap, start = 0) => many(n, i => new Osc(s.rate, i * gap + start)), filter = s => new Filter(s.rate), osc = (s, start) => new Osc(s.rate, start);
  const KITS = [], kit = (id, name, icon, hues, labels, more, make) => KITS.push({ id, name, icon, hues, labels, release: null, reverb: 18, echo: 0, echoTime: 0.28, ...more, make });

  // ---- Notes

  kit("neon", "Neon", "⚡", [0.50, 0.92], notes(minor, 45), { release: 0.35, reverb: 20, echo: 22, echoTime: 0.27 }, (n, s) => {
    const f = hz(scale(minor, 45, n)), cents = [-13, -6, 0, 7, 12], a = oscs(s, 5, 0.19), b = oscs(s, 5, 0.31, 0.1), up = cents.map(c => f * pow(2, c / 1200)), down = cents.map(c => f * pow(2, -c / 1200));
    const sub = osc(s), fl = filter(s), fr = filter(s);
    return s.sound(2.4, (t, v) => {
      let l = 0, r = 0;
      for (let i = 0; i < 5; i++) { l += a[i].saw(up[i]); r += b[i].saw(down[i]); }
      const cut = f * 1.6 + 7500 * fall(t, 6.5) + 500, amp = rise(t, 0.003) * fall(t, 1.9), low = sub.sine(f / 2) * 1.3;
      v[0] = fl.run(l + low, cut, 0.35).low * amp; v[1] = fr.run(r + low, cut, 0.35).low * amp;
    });
  });

  const voicings = [["Am9", [45, 52, 55, 59, 60]], ["Fmaj7", [41, 48, 53, 57, 64]], ["Cadd9", [48, 55, 60, 62, 64]], ["G6", [43, 50, 55, 59, 64]],
    ["Em7", [40, 47, 55, 62, 64]], ["Dm9", [38, 45, 53, 60, 64]], ["G/B", [47, 50, 55, 62, 67]], ["Fmaj9", [41, 48, 57, 60, 67]],
    ["Am7", [57, 60, 64, 67, 72]], ["F/A", [57, 60, 65, 69, 72]], ["C/G", [55, 60, 64, 67, 76]], ["Gsus4", [55, 60, 62, 67, 74]],
    ["Em/G", [55, 59, 64, 71, 76]], ["Dm7", [53, 60, 62, 69, 77]], ["E7", [52, 56, 62, 68, 71]], ["Cmaj9", [60, 64, 67, 71, 74]]];
  kit("chords", "Chords", "🎹", [0.72, 1.05], voicings.map(v => v[0]), { release: 0.5, reverb: 28, echo: 10, echoTime: 0.36 }, (n, s) => {
    const f = voicings[n][1].map(hz), o = oscs(s, 20, 0.137), fl = filter(s), fr = filter(s), sub = osc(s);
    return s.sound(3.6, (t, v) => {
      let l = 0, r = 0;
      for (let i = 0; i < 5; i++) { l += o[i * 4].saw(f[i] * 1.0045) + o[i * 4 + 1].saw(f[i] * 0.9975); r += o[i * 4 + 2].saw(f[i] * 0.9955) + o[i * 4 + 3].saw(f[i] * 1.0025); }
      const cut = 420 + 3200 * rise(t, 0.05) * fall(t, 1.5) + 260 * sin(t * 4), amp = rise(t, 0.012) * fall(t, 0.85), low = sub.sine(f[0]) * 2.2;
      v[0] = (fl.run(l, cut, 0.15).low + low) * amp; v[1] = (fr.run(r, cut, 0.15).low + low) * amp;
    });
  });

  kit("keys", "Keys", "☀️", [0.05, 0.16], notes(major, 48), { release: 0.25, reverb: 22, echo: 8, echoTime: 0.33 }, (n, s) => {
    const f = hz(scale(major, 48, n)), bright = 1 - n / 26, c = osc(s), m = osc(s), c2 = osc(s), tine = osc(s);
    return s.sound(3, (t, v) => {
      const body = c.sine(f, m.sine(f) * (0.35 + 1.7 * fall(t, 3.2)) * bright) + 0.35 * c2.sine(f * 2.003) * fall(t, 2.5), ping = tine.sine(f * 13.9) * 0.16 * fall(t, 17) * bright;
      const x = (body + ping) * rise(t, 0.002) * fall(t, 1.35), sway = 0.16 * sin(TAU * 4.6 * t);
      v[0] = x * (1 + sway); v[1] = x * (1 - sway);
    });
  });

  kit("organ", "Organ", "⛪", [0.02, 0.13], notes(major, 48), { release: 0.09, reverb: 26 }, (n, s) => {
    const f = hz(scale(major, 48, n)), pipes = [[0.5, 0.7], [1, 1], [1.5, 0.5], [2, 0.6], [3, 0.3], [4, 0.3], [6, 0.12], [8, 0.13]], o = oscs(s, 8, 0.37), click = filter(s);
    return s.sound(8, (t, v) => {
      const turn = TAU * 6.1 * t, bend = 1 + 0.0028 * sin(turn);            // the speaker spins, so pitch and loudness swing from side to side
      let x = 0;
      for (let i = 0; i < 8; i++) x += o[i].sine(f * pipes[i][0] * bend) * pipes[i][1];
      const y = tanh(x * 0.5) * rise(t, 0.004) * fall(t - 6, 1.6) + click.run(s.noise(), 2600, 0.3).band * 0.2 * fall(t, 160);
      v[0] = y * (1 + 0.28 * sin(turn)); v[1] = y * (1 - 0.28 * sin(turn));
    });
  });

  kit("bells", "Bells", "🔔", [0.45, 0.62], notes(major, 60), { release: 1.2, reverb: 42, echo: 16, echoTime: 0.41 }, (n, s) => {
    const f = hz(scale(major, 60, n)), a = osc(s), am = osc(s), b = osc(s), c = osc(s), d = osc(s);
    return s.sound(3.8, (t, v) => {
      const main = a.sine(f, am.sine(f * 3.5) * 1.5 * fall(t, 4.5)) * fall(t, 1.1), on = rise(t, 0.0015);
      v[0] = (main + 0.32 * b.sine(f * 2.76) * fall(t, 2.6) + 0.12 * c.sine(f * 5.4) * fall(t, 5.5)) * on;
      v[1] = (main + 0.32 * d.sine(f * 2.752) * fall(t, 2.4) - 0.10 * sin(TAU * f * 5.41 * t) * fall(t, 5)) * on;
    });
  });

  kit("marimba", "Marimba", "🥥", [0.02, 0.11], notes(minor, 57), { reverb: 20 }, (n, s) => {
    const f = hz(scale(minor, 57, n)), a = osc(s), b = osc(s), c = osc(s), knock = filter(s), ring = 4.2 + n * 0.22, side = 0.12 * (n % 4) - 0.18;
    return s.sound(1.6, (t, v) => {
      const bar = a.sine(f) * fall(t, ring) + 0.36 * b.sine(f * 3.93) * fall(t, 17) + 0.14 * c.sine(f * 9.3) * fall(t, 44), mallet = knock.run(s.noise(), 950, 0.4).band * 0.7 * fall(t, 95);
      const x = (bar + mallet) * rise(t, 0.001);
      v[0] = x * (1 - side); v[1] = x * (1 + side);
    });
  });

  // A plucked string: a burst of noise going round a loop that softens it a little each time.
  const pluck = (s, f, count, bright, ring, prepare) => {
    const period = s.rate / f - 0.5, size = floor(period), part = period - size, loop = new Float64Array(size), lp = filter(s), out = new Float64Array(count), keep = pow(0.001, 1 / (f * ring));
    for (let i = 0; i < size; i++) loop[i] = lp.run(s.noise(), bright).low;
    prepare(loop, size);
    let at = 0, last = 0, held = 0;
    for (let i = 0; i < count; i++) {
      const x = loop[at], soft = 0.5 * (x + last) * keep;
      loop[at] = soft + (held - soft) * part;                               // the part of a sample that keeps it in tune
      last = x; held = soft; at = at + 1 === size ? 0 : at + 1; out[i] = x;
    }
    return out;
  };
  kit("harp", "Harp", "🌿", [0.24, 0.42], notes(major, 50), { release: 0.9, reverb: 32, echo: 10, echoTime: 0.3 }, (n, s) => {
    const f = hz(scale(major, 50, n)), count = floor(3.2 * s.rate);
    const string = detune => pluck(s, f * detune, count, min(9000, f * 9), 4.2 / detune, (loop, size) => { let sum = 0; for (const x of loop) sum += x; for (let i = 0; i < size; i++) loop[i] -= sum / size; });
    const a = string(1), b = string(1.0012);
    return s.sound(3.2, (t, v) => { const i = min(floor(t * s.rate), count - 1), on = rise(t, 0.001); v[0] = (a[i] * 0.8 + b[i] * 0.35) * on; v[1] = (b[i] * 0.8 + a[i] * 0.35) * on; });
  });

  kit("steel", "Steel Drum", "🏝️", [0.11, 0.50], notes(major, 55), { reverb: 24, echo: 6, echoTime: 0.25 }, (n, s) => {
    const f = hz(scale(major, 55, n)), a = osc(s), am = osc(s), b = osc(s), c = osc(s), d = osc(s), tap = filter(s);
    return s.sound(1.9, (t, v) => {
      const first = a.sine(f * (1 + 0.012 * fall(t, 26)), am.sine(f * 2) * 0.9 * fall(t, 9)) * fall(t, 3.4);
      const octave = rise(t, 0.018) * 0.62 * fall(t, 4.4), twelfth = rise(t, 0.03) * 0.3 * fall(t, 6.5), hit = tap.run(s.noise(), 2300, 0.4).band * 0.35 * fall(t, 130), on = rise(t, 0.0012);
      v[0] = (first + b.sine(f * 2.004) * octave + d.sine(f * 3.01) * twelfth + hit) * on;
      v[1] = (first + b.sine(0, 0.9) * octave + c.sine(f * 2.99) * twelfth + hit) * on;
    });
  });

  kit("flute", "Flute", "🍃", [0.36, 0.56], notes(major, 60), { release: 0.14, reverb: 34, echo: 10, echoTime: 0.34 }, (n, s) => {
    const f = hz(scale(major, 60, n)), a = osc(s), b = osc(s), c = osc(s), air = filter(s), airR = filter(s), puff = filter(s);
    return s.sound(5, (t, v) => {
      const sway = sin(TAU * 5.2 * t) * rise(t - 0.25, 0.5), h = f * (1 + 0.004 * sway) * (1 - 0.018 * fall(t, 30)), tone = a.sine(h) + 0.24 * b.sine(h * 2) + 0.09 * c.sine(h * 3);
      const e = rise(t, 0.04) * (1 + 0.1 * sway) * fall(t - 3.2, 1.6), start = puff.run(s.noise(), 2400, 0.2).band * 0.45 * fall(t, 45) * rise(t, 0.003);
      v[0] = (tone + air.run(s.noise(), h * 2, 0.7).band * 0.1) * e + start; v[1] = (tone + airR.run(s.noise(), h * 2, 0.7).band * 0.1) * e + start;
    });
  });

  kit("choir", "Choir", "😇", [0.08, -0.12], notes(major, 48), { release: 0.7, reverb: 48, echo: 8, echoTime: 0.4 }, (n, s) => {
    // Voices are buzzes shaped by the mouth: these are the resonances of a sung "ah", a little higher for high notes.
    const f = hz(scale(major, 48, n)), up = 1 + n * 0.012, mouth = [[730, 1], [1090, 0.62], [2440, 0.30], [3400, 0.14]].map(m => [m[0] * up, m[1]]);
    const airL = filter(s), airR = filter(s), o = oscs(s, 6, 0.29), fl = mouth.map(() => filter(s)), fr = mouth.map(() => filter(s)), chest = osc(s), off = [0.9965, 1, 1.0042];
    return s.sound(6, (t, v) => {
      let l = 0, r = 0, a = 0, b = 0;
      for (let i = 0; i < 3; i++) { const wobble = 1 + 0.0065 * sin(TAU * (4.9 + i * 0.37) * t + i * 2) * rise(t - 0.15, 0.5); l += o[i].saw(f * off[i] * wobble); r += o[i + 3].saw(f * (2 - off[i]) * wobble); }
      for (let i = 0; i < 4; i++) { a += fl[i].run(l, mouth[i][0], 0.9).band * mouth[i][1]; b += fr[i].run(r, mouth[i][0] * 1.01, 0.9).band * mouth[i][1]; }
      const warm = chest.sine(f) * 0.35, e = rise(t, 0.11) * fall(t - 2.5, 0.8);
      v[0] = (airL.run(a, 4800).low * 0.35 + warm) * e; v[1] = (airR.run(b, 4800).low * 0.35 + warm) * e;
    });
  });

  kit("strings", "Strings", "🎻", [0.96, 1.12], notes(minor, 45), { release: 0.45, reverb: 40 }, (n, s) => {
    const f = hz(scale(minor, 45, n)), players = [-9, -4, 3, 8].map(c => pow(2, c / 1200)), l = oscs(s, 4, 0.23), r = oscs(s, 4, 0.41, 0.1), middle = osc(s, 0.6), sl = filter(s), sr = filter(s), wood = filter(s), woodR = filter(s);
    return s.sound(7, (t, v) => {
      const solo = middle.saw(f);
      let a = solo * 1.6, b = solo * 1.6;
      for (let i = 0; i < 4; i++) { const sway = 1 + 0.004 * sin(TAU * (5.1 + i * 0.23) * t + i * 1.9) * rise(t - 0.2, 0.6); a += l[i].saw(f * players[i] * sway); b += r[i].saw(f / players[i] * sway); }
      const cut = 600 + f * 2.6 + 900 * rise(t, 0.35), e = rise(t, 0.08) * fall(t - 4, 0.9), x = sl.run(a, cut, 0.1).low, y = sr.run(b, cut, 0.1).low;
      v[0] = (x + 0.5 * wood.run(x, 450, 0.3).band) * e; v[1] = (y + 0.5 * woodR.run(y, 470, 0.3).band) * e;
    });
  });

  kit("space", "Space", "🌙", [0.60, 0.84], notes(minor, 45), { release: 1.8, reverb: 55, echo: 24, echoTime: 0.48 }, (n, s) => {
    const f = hz(scale(minor, 45, n)), o = oscs(s, 8, 0.123), fl = filter(s), fr = filter(s);
    return s.sound(9, (t, v) => {
      const middle = o[0].saw(f * (1 + 0.0022 * sin(t * 1.9 + n))) + 0.8 * o[2].triangle(f / 2), l = middle + 0.8 * o[1].saw(f * 0.9968), r = middle + 0.8 * o[4].saw(f * 1.0032);
      const glow = 0.5 * rise(t, 1.6) * (0.6 + 0.4 * sin(t * 2.7)), cut = 250 + f * 1.5 + 1300 * rise(t, 1.8) * (1 + 0.45 * sin(t * 0.8 + n * 0.7)), amp = rise(t, 0.07) * fall(t - 3, 0.35);
      v[0] = (fl.run(l, cut, 0.3).low + glow * o[6].sine(f * 4.01)) * amp; v[1] = (fr.run(r, cut, 0.3).low + glow * o[7].sine(f * 3.99)) * amp;
    });
  });

  const rock = [0, 3, 5, 7, 10];
  kit("guitar", "Guitar", "🎸", [-0.02, 0.14], ["E", "G", "A", "B", "D", "E", "G", "A", ...many(8, n => note(scale(rock, 64, n)))], { release: 0.12, reverb: 16, echo: 13, echoTime: 0.32 }, (n, s) => {
    // Plucked strings through a hot amplifier: root, fifth and octave for the low eight keys, one string for the rest.
    const chord = n < 8, f = hz(chord ? scale(rock, 40, n) : scale(rock, 64, n - 8)), count = floor(3 * s.rate);
    const strings = (chord ? [f, f * 1.4983, f * 2.001] : [f, f * 1.0025]).map(h => pluck(s, h, count, min(7000, h * 14), 6, (loop, size) => {
      const near = max(1, floor(size / 7)), raw = loop.slice(); for (let i = 0; i < size; i++) loop[i] = raw[i] - raw[(i + size - near) % size];       // picked near the bridge
    }));
    const tight = filter(s), box = filter(s), box2 = filter(s), body = filter(s);
    return s.mono(3, t => {
      const i = min(floor(t * s.rate), count - 1); let x = 0;
      for (const one of strings) x += one[i];
      const hot = tanh(tight.run(x, 95).high * (5 + 16 * rise(t, 0.4)) + 0.12), out = box2.run(box.run(hot, 4300, 0.25).low, 4900, 0).low;
      return (out + 0.5 * body.run(out, 420, 0.3).band) * (rise(t, 0.002) * fall(t - 1.2, 1.8));
    });
  });

  kit("acid", "Acid", "🧪", [0.18, 0.36], ["", "Slide ", "Wob ", "Fast "].flatMap(p => ["A", "C", "D", "E"].map(x => p + x)), { release: 0.08, reverb: 8, echo: 12, echoTime: 0.19 }, (n, s) => {
    const f = hz([33, 36, 38, 40][n % 4] + (n >= 12 ? 12 : 0)), row = n >> 2, o = osc(s), o2 = osc(s, 0.4), sub = osc(s), flt = filter(s), flt2 = filter(s), wobble = [0, 0, TAU * 5, TAU * 10][row];
    return s.mono([0.7, 0.9, 2.2, 2.2][row], t => {
      const h = row === 1 ? f * (0.5 + 0.5 * rise(t, 0.12)) * (t > 0.3 ? 1 + rise(t - 0.3, 0.1) : 1) : f, raw = o.saw(h) + (row >= 2 ? o2.square(h * 1.006) * 0.7 : 0);
      const cut = row < 2 ? 140 + 3600 * fall(t, 7.5) : 180 + 2600 * pow(0.5 - 0.5 * cos(wobble * t), 2), twice = flt2.run(flt.run(raw, cut, 0.86).low, cut * 1.5, 0.3).low;
      return tanh((twice * 1.7 + sub.sine(h) * 0.8) * 1.4) * (rise(t, 0.002) * (row < 2 ? fall(t, 3.6) : fall(t - 1.4, 3)));
    });
  });

  // ---- Drums

  const kick = (s, low, drop, bend, decay, click, length) => { const o = osc(s), hp = filter(s); return s.mono(length, t => (tanh(o.sine(low + drop * fall(t, bend)) * 1.7) * fall(t, decay) + hp.run(s.noise(), 2600).high * click * fall(t, 220)) * rise(t, 0.0008)); };
  const snare = (s, tone, body, wires, length) => {
    const a = osc(s), b = osc(s), hl = filter(s), hr = filter(s);
    return s.sound(length, (t, v) => {
      const drum = (a.sine(tone * (1 + 0.5 * fall(t, 60))) + 0.6 * b.sine(tone * 1.78)) * fall(t, 19) * body;
      v[0] = drum + hl.run(s.noise(), 1500).high * fall(t, wires) * 0.7; v[1] = drum + hr.run(s.noise(), 1500).high * fall(t, wires) * 0.7;
    });
  };
  const clap = (s, tail) => {
    const fl = filter(s), fr = filter(s);
    return s.sound(0.6, (t, v) => {
      let e = 0;
      for (let k = 0; k < 3; k++) { const u = t - k * 0.0115; if (u > 0) e += fall(u, 190) * rise(u, 0.0008); }
      if (t > 0.03) e += 0.75 * fall(t - 0.03, tail);
      v[0] = fl.run(s.noise(), 1350, 0.45).band * e; v[1] = fr.run(s.noise(), 1450, 0.45).band * e;
    });
  };
  // Hi-hats and cymbals: a cluster of clashing square waves, with only the top kept.
  const metal = (s, decay, length, { cut = 7200, pitch = 1, hiss = 0.35, bell = 0 } = {}) => {
    const f = [205.3, 304.4, 369.6, 522.7, 540, 800].map(x => x * 1.62 * pitch), o = oscs(s, 6, 0.17), a = filter(s), b = filter(s), c = filter(s), c2 = filter(s), ding = osc(s);
    return s.sound(length, (t, v) => {
      let x = 0;
      for (let i = 0; i < 6; i++) x += o[i].square(f[i]);
      const tin = b.run(a.run(x / 2.4, cut, 0.2).high, cut, 0).high, left = c.run(s.noise(), cut * 0.8).high * hiss, right = c2.run(s.noise(), cut * 0.8).high * hiss;
      const e = fall(t, decay) * rise(t, 0.0006), d = ding.sine(3150 * pitch) * bell * fall(t, 6);
      v[0] = (tin + left + d) * e; v[1] = (tin + right + d) * e;
    });
  };
  const tom = (s, f, skin = 0.1, decay = 6.5, length = 0.8) => { const o = osc(s), lp = filter(s); return s.mono(length, t => (o.sine(f * (1 + 0.55 * fall(t, 22))) * fall(t, decay) + lp.run(s.noise(), 1800, 0.2).band * skin * 3 * fall(t, 45)) * rise(t, 0.001)); };
  const hits = (s, seconds, list) => {
    const count = floor(seconds * s.rate), out = { l: new Float32Array(count), r: new Float32Array(count) };
    for (const [at, make, level] of list) { const one = make(), start = floor(at * s.rate), k = Math.fround(level); for (let i = 0; i < one.l.length && start + i < count; i++) { out.l[start + i] += Math.fround(one.l[i] * k); out.r[start + i] += Math.fround(one.r[i] * k); } }
    return out;
  };
  const backwards = x => ({ l: x.l.reverse(), r: x.r.reverse() });

  kit("808", "808", "💥", [0.94, 1.12], ["Boom", "Kick", "Snare", "Clap", "Hat", "Open", "Cowbell", "Rim", "Low Tom", "Mid Tom", "High Tom", "Crash", "Sub A", "Sub C", "Sub D", "Sub E"], { reverb: 7, chokes: [4, 5] }, (n, s) => {
    switch (n) {
      case 0: return kick(s, 46, 115, 34, 3, 0.25, 1.3);
      case 1: return kick(s, 54, 210, 46, 8.5, 0.5, 0.5);
      case 2: return snare(s, 182, 0.9, 15, 0.45);
      case 3: return clap(s, 13);
      case 4: return metal(s, 58, 0.14);
      case 5: return metal(s, 7.5, 0.7);
      case 6: { const a = osc(s), b = osc(s, 0.3), f = filter(s); return s.mono(0.6, t => f.run(a.square(562) + b.square(845), 1150, 0.35).band * (0.6 * fall(t, 38) + 0.4 * fall(t, 8))); }
      case 7: { const a = osc(s), b = osc(s); return s.mono(0.12, t => tanh((a.sine(1720) * 0.8 + b.sine(470)) * 2.2) * fall(t, 75)); }
      case 8: case 9: case 10: return tom(s, [84, 124, 176][n - 8]);
      case 11: return metal(s, 2.4, 2, { cut: 4600, hiss: 0.6 });
    }
    const f = hz([33, 36, 38, 40][n - 12]), o = osc(s);
    return s.mono(1.7, t => tanh(o.sine(f * (1 + 0.9 * fall(t, 48))) * 2.1) * rise(t, 0.001) * fall(t, 1.5));
  });

  kit("club", "Club", "🔊", [0.78, 1], ["Kick", "Clap", "Snare", "Stab", "Hat", "Open", "Shaker", "Ride", "Conga", "Bongo", "Tambo", "Crash", "Riser", "Drop", "Reverse", "Roll"], { reverb: 13, chokes: [4, 5] }, (n, s) => {
    const f = filter(s), g = filter(s), o = osc(s);
    switch (n) {
      case 0: return kick(s, 51, 240, 52, 6.2, 0.8, 0.6);
      case 1: return clap(s, 9);
      case 2: return snare(s, 205, 0.8, 11, 0.5);
      case 3: {
        const h = [57, 60, 64, 69].map(hz), saws = oscs(s, 12, 0.21);
        return s.sound(0.7, (t, v) => {
          let l = 0, r = 0;
          for (let i = 0; i < 4; i++) { const c = saws[i + 8].saw(h[i]); l += c + 0.7 * saws[i].saw(h[i] * 1.005); r += c + 0.7 * saws[i + 4].saw(h[i] * 0.995); }
          const cut = 500 + 5200 * fall(t, 11), e = rise(t, 0.002) * fall(t, 6);
          v[0] = f.run(l, cut, 0.35).low * e; v[1] = g.run(r, cut, 0.35).low * e;
        });
      }
      case 4: return metal(s, 46, 0.18, { cut: 8200, pitch: 1.12 });
      case 5: return metal(s, 8.5, 0.6, { cut: 7800, pitch: 1.12 });
      case 6: return s.mono(0.16, t => f.run(s.noise(), 7600, 0.35).band * rise(t, 0.022) * fall(t - 0.022, 42));
      case 7: return metal(s, 3.4, 1.4, { cut: 6000, pitch: 1.3, hiss: 0.12, bell: 0.35 });
      case 8: return tom(s, 205, 0.22, 11, 0.45);
      case 9: return tom(s, 345, 0.26, 17, 0.32);
      case 10: return s.mono(0.4, t => f.run(s.noise(), 8200, 0.3).high * (0.55 + 0.45 * sin(TAU * 31 * t)) * fall(t, 11) * rise(t, 0.002));
      case 11: return metal(s, 1.9, 2.4, { cut: 4200, pitch: 1.1, hiss: 0.8 });
      case 12: return s.sound(2, (t, v) => {
        const k = t / 2, air = f.run(s.noise(), 300 * pow(30, k), 0.5).band, tone = g.run(o.saw(110 * pow(8, k)), 400 * pow(20, k), 0.3).low, e = k * k * (1 + 0.35 * sin(TAU * (4 + 12 * k) * t));
        v[0] = (air * 1.3 + tone * 0.35) * e; v[1] = (air * 1.3 - tone * 0.35) * e;
      });
      case 13: return s.mono(2, t => tanh(o.sine(30 + 75 * fall(t, 1.9)) * 1.9) * fall(t, 1.1) * rise(t, 0.002) + f.run(s.noise(), 200 + 5200 * fall(t, 6)).low * fall(t, 4));
      case 14: return backwards(metal(s, 3, 1.3, { cut: 4200, pitch: 1.1, hiss: 0.8 }));
    }
    const list = [];
    for (let at = 0, gap = 0.125, level = 0.35; at < 1; at += gap, gap = max(0.032, gap * 0.87), level = min(1, level + 0.06)) list.push([at, () => snare(s, 205, 0.6, 24, 0.2), level]);
    return hits(s, 1.25, list);
  });

  // A big drum's skin. It rings at these odd steps above its lowest note.
  const skin = (s, f, decay, slap, length) => {
    const a = osc(s), b = osc(s), c = osc(s), stick = filter(s), thump = filter(s);
    return s.mono(length, t => {
      const bend = 1 + 0.28 * fall(t, 26), ring = a.sine(f * bend) * fall(t, decay) + 0.42 * b.sine(f * 1.59 * bend) * fall(t, decay * 1.9) + 0.24 * c.sine(f * 2.14 * bend) * fall(t, decay * 2.6);
      const hit = stick.run(s.noise(), 1100, 0.2).band * slap * fall(t, 60) + thump.run(s.noise(), 260).low * slap * fall(t, 16);
      return tanh((ring + hit) * 1.5) * rise(t, 0.001);
    });
  };
  const wood = (s, f, speed) => { const a = osc(s), b = osc(s), tick = filter(s); return s.mono(0.25, t => (a.sine(f) + 0.6 * b.sine(f * 1.71) + tick.run(s.noise(), f * 2, 0.3).band * fall(t, 200)) * fall(t, speed) * rise(t, 0.0008)); };
  const gong = (s, seconds) => {
    const parts = [92, 136, 194, 254, 327, 453, 611].map((f, i) => [f, 0.02 + 0.05 * i, 0.55 + 0.28 * i]), l = oscs(s, 7, 0.19), r = oscs(s, 7, 0.19, 0.08), shine = filter(s);
    return s.sound(seconds, (t, v) => {
      let x = 0, y = 0;
      for (let i = 0; i < 7; i++) { const [f, wait, fade] = parts[i], k = rise(t, wait) * fall(t, fade); x += l[i].sine(f) * k; y += r[i].sine(f * 1.002) * k; }       // the high tones bloom late
      const hiss = shine.run(s.noise(), 3800, 0.2).band * 0.5 * rise(t, 0.25) * fall(t, 1.6);
      v[0] = x + hiss; v[1] = y + hiss;
    });
  };
  kit("taiko", "Taiko", "🥁", [-0.04, 0.09], ["Boom", "Deep", "Low", "Mid", "High", "Rim", "Stick", "Clack", "Gong", "Chime", "Shaker", "Roll", "Slam", "Thunder", "Swell", "Double"], { reverb: 30 }, (n, s) => {
    const f = filter(s), g = filter(s), slow = filter(s);
    switch (n) {
      case 0: return skin(s, 48, 2.6, 0.7, 1.7);
      case 1: return skin(s, 63, 3.4, 0.7, 1.3);
      case 2: return skin(s, 86, 4.6, 0.8, 1);
      case 3: return skin(s, 124, 6.5, 0.9, 0.8);
      case 4: return skin(s, 196, 9, 1, 0.55);
      case 5: return wood(s, 640, 34);
      case 6: return wood(s, 1180, 42);
      case 7: return wood(s, 1750, 55);
      case 8: return gong(s, 5);
      case 9: return metal(s, 5, 1.1, { cut: 3000, pitch: 1.2, hiss: 0.05, bell: 1.4 });
      case 10: return s.mono(0.2, t => f.run(s.noise(), 6200, 0.35).band * rise(t, 0.03) * fall(t - 0.03, 34));
      case 13: return s.sound(3.2, (t, v) => {
        const rumble = 0.55 + 2.4 * abs(slow.run(s.noise(), 7).low), cut = 90 + 900 * fall(t, 5), e = rise(t, 0.01) * fall(t, 1.1) * rumble;
        v[0] = f.run(s.noise(), cut, 0.2).low * e; v[1] = g.run(s.noise(), cut, 0.2).low * e;
      });
      case 14: return backwards(gong(s, 1.8));
    }
    const list = n === 11 ? many(14, k => [1.15 * (1 - pow(1 - k / 14, 1.5)), 96, 0.4 + 0.045 * k]) : n === 12 ? [[0, 48, 1], [0.012, 86, 0.9], [0.02, 640, 0.4]] : [[0, 86, 0.8], [0.13, 63, 1]];
    return hits(s, 1.9, list.map(([at, h, level]) => [at, () => h > 500 ? wood(s, h, 34) : skin(s, h, 300 / h, 0.8, 0.9), level]));
  });

  kit("lofi", "Lo-Fi", "🎧", [0.58, 0.98], ["Kick", "Snare", "Hat", "Vinyl", "Dm9", "G13", "Cmaj9", "Am9", "Bass D", "Bass G", "Bass C", "Bass A", "E5", "G5", "A5", "C6"], { reverb: 15, echo: 9, echoTime: 0.37 }, (n, s) => {
    const soft = (midi, seconds, decay) => {
      const f = midi.map(hz), o = f.map(() => osc(s)), m = f.map(() => osc(s)), lp = filter(s), hiss = filter(s);
      return s.sound(seconds, (t, v) => {
        const wow = 1 + 0.0035 * sin(TAU * 0.9 * t + n) + 0.0012 * sin(TAU * 6.3 * t);                           // a tired tape player
        let x = 0;
        for (let i = 0; i < f.length; i++) x += o[i].sine(f[i] * wow, m[i].sine(f[i] * wow) * (0.3 + 1.3 * fall(t, 3.5)));
        const y = lp.run(tanh(x / f.length * 1.6), 1900, 0.1).low * fall(t, decay) * rise(t, 0.006) + hiss.run(s.noise(), 4000).band * 0.006;
        v[0] = y * (1 + 0.1 * sin(t * 5)); v[1] = y * (1 - 0.1 * sin(t * 5));
      });
    };
    const lp = filter(s), body = osc(s), crack = filter(s), o2 = osc(s);
    switch (n) {
      case 0: return kick(s, 57, 95, 38, 9, 0.18, 0.45);
      case 1: return s.mono(0.4, t => lp.run(round((body.sine(188) * 0.7 * fall(t, 24) + crack.run(s.noise(), 1700, 0.2).band * 1.4 * fall(t, 17)) * 14) / 14, 5200, 0.1).low * rise(t, 0.001));
      case 2: return metal(s, 44, 0.14, { cut: 6000, pitch: 0.92, hiss: 0.3 });
      case 3: {
        let pop = 0;
        return s.sound(4, (t, v) => {
          if (s.noise() > 0.99965) pop = s.noise() * 1.4;
          const c = lp.run(pop, 3200, 0.5).band + s.noise() * 0.025, e = rise(t, 0.3) * fall(t - 3, 4);
          pop *= 0.82; v[0] = c * e; v[1] = c * e * 0.8 + s.noise() * 0.012 * e;
        });
      }
      case 4: return soft([50, 57, 60, 64, 65], 3, 1.1);
      case 5: return soft([43, 53, 59, 64, 69], 3, 1.1);
      case 6: return soft([48, 55, 59, 62, 64], 3, 1.1);
      case 7: return soft([45, 55, 59, 60, 64], 3, 1.1);
      case 8: case 9: case 10: case 11: { const f = hz([38, 43, 36, 45][n - 8]); return s.mono(1.3, t => lp.run(tanh((body.sine(f) + 0.3 * o2.triangle(f)) * 1.8), 700, 0.1).low * rise(t, 0.004) * fall(t, 2.4)); }
    }
    return soft([[76, 79, 81, 84][n - 12]], 1.8, 2.2);
  });

  // ---- Games and space ships

  const tune = (s, list, width, tail) => {                                  // a row of beeps: [note, seconds]
    const o = osc(s); let i = 0, start = 0;
    return s.mono(list.reduce((a, x) => a + x[1], tail), t => {
      while (i < list.length - 1 && t >= start + list[i][1]) { start += list[i][1]; i++; }
      return o.square(hz(list[i][0]), width) * (i === list.length - 1 ? fall(t - start, 7) : 1 - 0.35 * (t - start) / list[i][1]);
    });
  };
  const slide = (s, from, to, seconds, decay) => { const o = osc(s); return s.mono(seconds, t => o.square(from * pow(to / from, t / seconds), 0.3) * fall(t, decay) * rise(t, 0.001)); };
  const rumble = (s, seconds, from, to, decay) => {                         // old game console noise: random steps that get slower
    let hold = 0, clock = 1;
    return s.mono(seconds, t => { clock += from * pow(to / from, t / seconds) / s.rate; if (clock >= 1) { clock -= 1; hold = s.noise() > 0 ? 1 : -1; } return hold * fall(t, decay) * rise(t, 0.0008); });
  };
  kit("arcade", "Arcade", "👾", [0.33, 0.55], [...many(8, n => note(scale(major, 60, n))), "Coin", "Jump", "Laser", "Power Up", "Boom", "Hit", "Bonus", "Game Over"], { reverb: 5, echo: 8, echoTime: 0.15 }, (n, s) => {
    switch (n) {
      case 8: return tune(s, [[79, 0.06], [86, 0.08]], 0.5, 0.35);
      case 9: return slide(s, 210, 760, 0.2, 3);
      case 10: return slide(s, 2100, 130, 0.28, 6);
      case 11: return tune(s, [60, 64, 67, 72, 67, 72, 76, 79, 84].map(m => [m, 0.052]), 0.25, 0.25);
      case 12: return rumble(s, 1, 9000, 350, 4.2);
      case 13: return rumble(s, 0.18, 5200, 900, 18);
      case 14: return tune(s, [[72, 0.075], [74, 0.075], [79, 0.075], [77, 0.075], [81, 0.075], [84, 0.09]], 0.5, 0.3);
      case 15: return tune(s, [[67, 0.17], [64, 0.17], [61, 0.2], [58, 0.24], [55, 0.3]], 0.4, 0.5);
    }
    const f = hz(scale(major, 60, n)), o = osc(s), o2 = osc(s);
    return s.sound(0.75, (t, v) => {
      const h = f * (1 + 0.006 * sin(TAU * 6 * t) * rise(t - 0.12, 0.1)), e = rise(t, 0.001) * fall(t, 3.6), a = o.square(h, 0.25) * e, b = o2.square(h * 1.004, 0.5) * e * 0.6;
      v[0] = a + b * 0.4; v[1] = a * 0.6 + b;
    });
  });

  kit("scifi", "Sci-Fi", "🛸", [0.40, 0.78], ["Laser", "Blaster", "Zap", "Blast", "Beam Up", "Warp", "Shield", "Swoosh", "Droid", "Alien", "Radar", "Saucer", "Glitch", "Alarm", "Bubble", "Shutdown"], { reverb: 24, echo: 20, echoTime: 0.21 }, (n, s) => {
    const a = osc(s), b = osc(s), c = osc(s), d = osc(s, 0.3), f = filter(s), g = filter(s);
    switch (n) {
      case 0: return s.mono(0.4, t => (a.saw(180 + 2600 * fall(t, 11)) * 0.5 + b.sine(180 + 2600 * fall(t, 11))) * fall(t, 6) * rise(t, 0.001));
      case 1: return s.mono(0.4, t => tanh((a.sine(90 + 900 * fall(t, 16), b.sine(310) * 3) + f.run(s.noise(), 3000 * fall(t, 9) + 200).low) * 1.6) * fall(t, 9));
      case 2: { let h = 400, next = 0; return s.sound(0.45, (t, v) => { if (t >= next) { h = 300 + 2600 * abs(s.noise()); next += 0.013; } const x = a.saw(118) * b.sine(h) * fall(t, 5); v[0] = x; v[1] = x * (0.6 + 0.4 * sin(t * 90)); }); }
      case 3: return s.sound(2, (t, v) => {
        const sub = tanh(a.sine(34 + 60 * fall(t, 3)) * 1.8) * fall(t, 1.8), cut = 90 + 4200 * fall(t, 3.6);
        v[0] = sub + f.run(s.noise(), cut).low * 1.5 * fall(t, 2.4); v[1] = sub + g.run(s.noise(), cut).low * 1.5 * fall(t, 2.4);
      });
      case 4: return s.sound(1.4, (t, v) => {
        const h = 300 * pow(2, floor(t * 18) / 12 * 1.4), e = rise(t, 0.02) * fall(t - 0.9, 5) * (0.55 + 0.45 * sin(TAU * 18 * t));
        v[0] = (a.sine(h) + 0.4 * b.sine(h * 2.01)) * e; v[1] = (c.sine(h * 1.5) + 0.4 * d.sine(h * 2.99)) * e;
      });
      case 5: return s.sound(1.8, (t, v) => {
        const k = t / 1.8, h = 55 * pow(2, 3.2 * k * k), e = rise(t, 0.05) * (k < 0.92 ? 1 : (1 - k) / 0.08), cut = 200 * pow(45, k);
        v[0] = f.run(a.saw(h) + b.saw(h * 1.008), cut, 0.5).low * e; v[1] = g.run(c.saw(h * 0.993) + d.saw(h * 1.004), cut, 0.5).low * e;
      });
      case 6: return s.sound(1.6, (t, v) => {
        const e = rise(t, 0.06) * fall(t - 0.8, 4), w = 0.5 + 0.5 * sin(TAU * 7.5 * t);
        v[0] = f.run(a.saw(110) + b.saw(110.7), 260 + 1700 * w, 0.75).band * e; v[1] = g.run(c.saw(109.4), 260 + 1700 * (1 - w), 0.75).band * e * 1.6;
      });
      case 7: return s.sound(0.8, (t, v) => { const k = t / 0.8, x = f.run(s.noise(), 300 + 5200 * pow(sin(PI * k), 2), 0.55).band * pow(sin(PI * k), 1.5); v[0] = x * (1 - k) * 1.8; v[1] = x * k * 1.8; });
      case 8: {
        let h = 900, next = 0, on = 1;
        return s.mono(0.95, t => {
          if (t >= next) { h = 520 * pow(2, floor(12 * (s.noise() + 1)) / 12); next += 0.055 + 0.03 * abs(s.noise()); on = s.noise() > -0.75 ? 1 : 0; }
          return a.sine(h * (1 + 0.05 * sin(TAU * 40 * t))) * on * fall(t - 0.8, 25);
        });
      }
      case 9: return s.sound(1.5, (t, v) => {
        const h = 420 * (1 + 0.32 * sin(TAU * 1.3 * t)) * (1 + 0.03 * sin(TAU * 7 * t)), e = rise(t, 0.08) * fall(t - 1, 6);
        v[0] = (a.sine(h) + 0.25 * b.sine(h * 2)) * e; v[1] = (c.sine(h * 1.004) + 0.25 * d.sine(h * 2.01)) * e;
      });
      case 10: return s.sound(1.6, (t, v) => { const one = a.sine(1240, 0.8 * sin(TAU * 1240 * t)) * fall(t, 5.5), two = t > 0.42 ? 0.45 * b.sine(1240) * fall(t - 0.42, 6) : 0; v[0] = one + two * 0.3; v[1] = one * 0.5 + two; });
      case 11: return s.sound(1.8, (t, v) => { const e = rise(t, 0.1) * fall(t - 1.2, 5); v[0] = a.sine(520 + 210 * sin(TAU * 5.2 * t)) * e; v[1] = b.sine(780 + 260 * sin(TAU * 5.2 * t + 1.5)) * e; });
      case 12: {
        let hold = 0, count = 0;
        return s.mono(0.65, t => { const chunk = floor(t * 16), step = 6 + chunk % 5 * 9; if (++count % step === 0) hold = round(a.square(140 * pow(2, chunk % 4) * step) * 5) / 5; return hold * (chunk % 3 === 2 ? 0 : 1) * fall(t, 1.6); });
      }
      case 13: return s.mono(1, t => f.run(a.square(floor(t * 6) % 2 ? 920 : 690, 0.5), 2600, 0.2).low * fall(t - 0.9, 40) * rise(t, 0.004));
      case 14: return s.sound(0.42, (t, v) => { const one = a.sine(380 + 5200 * t) * fall(t, 22), two = t > 0.13 ? b.sine(560 + 6800 * (t - 0.13)) * fall(t - 0.13, 24) : 0; v[0] = one + two * 0.35; v[1] = one * 0.35 + two; });
    }
    return s.sound(1.6, (t, v) => { const k = t / 1.6, h = 620 * pow(0.055, k), cut = 3800 * pow(0.05, k) + 80; v[0] = f.run(a.saw(h), cut, 0.4).low * (1 - k); v[1] = g.run(b.saw(h * 1.01), cut, 0.4).low * (1 - k); });
  });

  // ---- Making the sounds

  // Same loudness for every sound, judged the way ears do (treble counts more, deep bass less, over its loudest 60 ms), and nothing over -1.4 dB.
  const even = (s, rate) => {
    const n = s.l.length, w = max(1, min(n, floor(0.06 * rate))), tail = floor(0.012 * rate), k = TAU * 9 / rate;
    const centred = x => { let low = 0; const out = new Float64Array(n); for (let i = 0; i < n; i++) { low += (x[i] - low) * k; out[i] = x[i] - low; } return out; };
    const heard = x => { const shelf = new Filter(rate), bass = new Filter(rate); return x.map(v => bass.run(v + 0.585 * shelf.run(v, 1500).high, 42).high); };
    const l = centred(s.l), r = centred(s.r);
    for (let i = max(0, n - tail); i < n; i++) { const e = (n - 1 - i) / tail; l[i] *= e; r[i] *= e; }
    const a = heard(l), b = heard(r);
    let peak = 0, sum = 0, best = 0;
    for (let i = 0; i < n; i++) {
      peak = max(peak, abs(l[i]), abs(r[i])); sum += (a[i] * a[i] + b[i] * b[i]) / 2;
      if (i >= w) sum -= (a[i - w] * a[i - w] + b[i - w] * b[i - w]) / 2;
      best = max(best, sum / w);
    }
    if (!peak) return s;
    const g = min(0.85 / peak, 0.2 / max(sqrt(best), 1e-6));
    return { l: Float32Array.from(l, v => v * g), r: Float32Array.from(r, v => v * g) };
  };

  const ORDER = ["neon", "chords", "keys", "organ", "bells", "marimba", "harp", "steel", "flute", "choir", "strings", "space", "guitar", "acid", "808", "club", "taiko", "lofi", "arcade", "scifi"];
  KITS.sort((a, b) => ORDER.indexOf(a.id) - ORDER.indexOf(b.id));
  const hue = h => { const k = (h - floor(h)) * 6, part = d => floor(255 * max(0, min(1, abs((k + d) % 6 - 3) - 1))); return [part(0), part(4), part(2)]; };
  for (const k of KITS) k.colours = many(16, i => hue(k.hues[0] + (k.hues[1] - k.hues[0]) * (3 - (i >> 2) + i % 4) / 6));      // from the bottom left key to the top right one

  globalThis.Sounds = {
    KITS, named: id => KITS.find(k => k.id === id) || KITS[0],
    render: (k, n, rate) => even(k.make(n, new Synth(rate, n * 7919 + k.id.length)), rate),
    noteOf: key => (3 - (key >> 2)) * 4 + key % 4,                          // which of the 16 sounds a key plays: sound 0 is on the bottom left. It works both ways round.
  };
})();
