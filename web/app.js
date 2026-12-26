// The page: everything you see, and keeping the pad in step with it.
(() => {
  "use strict";
  const { max, min, sin, abs, hypot, floor, pow } = Math, $ = (s, r = document) => r.querySelector(s), all = (s, r = document) => [...r.querySelectorAll(s)];
  const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
  const query = new URLSearchParams(location.search);                         // ?demo tries it without a pad, ?system=windows shows it for Windows
  const MINE = query.get("system") || (/Mac/i.test(navigator.userAgent) ? "mac" : "windows");       // Linux and Chromebooks use the same shortcuts as Windows
  const MAX_LAYERS = 6, MAX_BYTES = 36000;                                    // the Pico's memory is small
  const calm = matchMedia("(prefers-reduced-motion: reduce)");

  const ICONS = {
    keys: '<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M7 10h.01M11 10h.01M15 10h.01M8 14h8"/>', app: '<rect x="4" y="4" width="7" height="7" rx="1.6"/><rect x="13" y="4" width="7" height="7" rx="1.6"/><rect x="4" y="13" width="7" height="7" rx="1.6"/><rect x="13" y="13" width="7" height="7" rx="1.6"/>',
    url: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c3.4 3 3.4 14 0 17M12 3.5c-3.4 3-3.4 14 0 17"/>', media: '<path class="f" d="M4.5 6.5v11l8-5.5z"/><path d="M16 6.5v11M20 6.5v11"/>', mouse: '<rect x="7" y="3.5" width="10" height="17" rx="5"/><path d="M12 7.5v3"/>',
    text: '<path d="M4 6.5h10M9 6.5v11M18.5 4.5v15M16.5 4.5h4M16.5 19.5h4"/>', macro: '<path d="M9.5 6h11M9.5 12h11M9.5 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01"/>', file: '<path d="M3.5 7.5v10a2 2 0 0 0 2 2h13a2 2 0 0 0 2-2v-8a2 2 0 0 0-2-2H12l-2-2.5H5.5a2 2 0 0 0-2 2z"/>',
    layer: '<path d="M12 4l8.5 4.5L12 13 3.5 8.5zM4 13l8 4.3 8-4.3"/>', music: '<path d="M9 18V6l10-2v11.5"/><circle class="f" cx="6.7" cy="18" r="2.3"/><circle class="f" cx="16.7" cy="15.5" r="2.3"/>', none: '<circle cx="12" cy="12" r="8"/><path d="M6.4 6.4l11.2 11.2"/>', shortcut: '<rect x="4" y="4" width="11" height="11" rx="3"/><rect x="9" y="9" width="11" height="11" rx="3"/>',
    wait: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3.5 2"/>', play: '<path class="f" d="M4.5 6.5v11l8-5.5z"/><path d="M16 6.5v11M20 6.5v11"/>', next: '<path class="f" d="M4 6.5v11l7-5.5zM12.5 6.5v11l7-5.5z"/>', previous: '<path class="f" d="M20 6.5v11L13 12zM11.5 6.5v11l-7-5.5z"/>',
    louder: '<path class="f" d="M4 9.5v5h3.5L12 18.500V5.500L7.500 9.500z"/><path d="M15.500 9a4 4 0 0 1 0 6M18 6.500a8 8 0 0 1 0 11"/>', quieter: '<path class="f" d="M4 9.500v5h3.500L12 18.500V5.500L7.500 9.500z"/><path d="M15.500 9a4 4 0 0 1 0 6"/>', mute: '<path class="f" d="M4 9.500v5h3.500L12 18.500V5.500L7.500 9.500z"/><path d="M15.500 9.500l5 5M20.500 9.500l-5 5"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.600 5.600l1.400 1.400M17 17l1.400 1.400M5.600 18.400L7 17M17 7l1.400-1.400"/>', dim: '<circle cx="12" cy="12" r="3"/><path d="M12 6h.01M12 18h.01M6 12h.01M18 12h.01"/>', up: '<path d="M12 19V5M6 11l6-6 6 6"/>', down: '<path d="M12 5v14M6 13l6 6 6-6"/>',
    undo: '<path d="M8.500 6L4 10.500 8.500 15M4.500 10.500H14a5 5 0 0 1 0 10h-3"/>', more: '<path d="M5.500 12h.01M12 12h.01M18.500 12h.01" stroke-width="3"/>', test: '<path d="M9 12V5.500a1.700 1.700 0 0 1 3.400 0V11l5 1.200a2.200 2.200 0 0 1 1.600 2.500l-.8 4.300H11l-4.500-5.300a1.600 1.600 0 0 1 2.500-2z"/>', star: '<path class="f" d="M11 4l1.700 4.800L17.500 10.500l-4.800 1.700L11 17l-1.700-4.800L4.500 10.500l4.800-1.700zM18.500 15l.8 2.200 2.200.8-2.200.8-.8 2.200-.8-2.200-2.200-.8 2.200-.8z"/>',
    hold: '<path class="f" d="M9 12.500V5.500a1.700 1.700 0 0 1 3.400 0V11l5 1.200a2.200 2.200 0 0 1 1.600 2.500l-.8 4.300H11l-4.500-5.300a1.600 1.600 0 0 1 2.500-2z"/>',
    plug: '<path d="M9 3.500V8M15 3.500V8M6.500 8h11v3.500a5.500 5.500 0 0 1-11 0zM12 17v3.500"/>', ok: '<path d="M5 12.500l4.500 4.500L19 7.500"/>', edit: '<path d="M5 19l1-4L16 5l3 3L9 18z"/>', bin: '<path d="M5 7h14M10 7V4.500h4V7M7 7l1 12.500h8L17 7"/>', plus: '<path d="M12 5v14M5 12h14"/>' };
  const icon = n => `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${ICONS[n] || ICONS.none}</svg>`;
  const KINDS = [["keys", "Keys"], ["app", "App"], ["url", "Website"], ["media", "Media"], ["mouse", "Mouse"], ["text", "Text"], ["macro", "Macro"], ["file", "File"], ["layer", "Layer"], ["music", "Music"], ["none", "Nothing"]];

  // ---- What the page knows

  const st = { cfg: Data.starter(MINE), layer: 0, key: 0, tab: "Key", when: "tap", on: false, demo: false, loaded: false, down: new Set(), presses: {}, testing: false, undo: [], edited: 0,
    stored: "", saving: "", note: "", asked: false, old: false, music: false, record: null, step: null, hi: 0 };
  let link = null, sent = null, arriving = null, pushing, autosave, checking, noteTimer;
  const drive = new Drive(), player = new Player(), text = () => JSON.stringify(st.cfg), dirty = () => st.loaded && text() !== st.stored;
  const keyNow = () => st.cfg.layers[st.layer].keys[st.key], system = () => st.cfg.system === "mac" ? "mac" : "windows", top = c => { const { layers, ...rest } = c; return rest; };
  const memory = { get: (k, d) => { try { return JSON.parse(localStorage.getItem("macropad." + k)) ?? d; } catch { return d; } }, set: (k, v) => { try { localStorage.setItem("macropad." + k, JSON.stringify(v)); } catch { /* private window */ } } };
  const tune = { kit: "neon", show: "shockwave", beat: "off", tempo: 120, arp: false, volume: 0.75, ...memory.get("music", {}) }, show = new Show(tune.show, Sounds.named(tune.kit).colours);
  player.volume = tune.volume; player.choice = { kit: tune.kit, beat: tune.beat, tempo: tune.tempo, arp: tune.arp };

  // ---- Talking to the pad

  const send = m => { if (st.on) link.send(m); };
  function use(newLink) {
    link = newLink;
    link.onword = received;
    link.onstate = on => {
      st.on = on; sent = null; arriving = null; letGo();
      if (on) { st.old = false; setTimeout(() => { if (st.on && !st.hi) greet(); }, 700); } else { st.hi = 0; st.saving = ""; setMusic(false); st.testing = false; }
      draw();
    };
  }
  async function connect(port) {
    try {
      const pad = new PadLink(); use(pad); if (st.demo) { st.demo = false; st.loaded = false; st.stored = ""; }      // otherwise, changes made while it was unplugged are still to be sent
      await pad.open(port || await PadLink.choose());
      await drive.again(false); draw();
    } catch (e) {
      if (e.name === "NotFoundError") return;                                 // closed the list without choosing
      say(e.name === "InvalidStateError" ? "The pad is already connected." : "Something else is using the pad. Close it (such as Thonny, Mu or another tab with this page), then try again.");
    }
  }
  function demo() { st.demo = true; st.loaded = false; st.stored = ""; use(new DemoPad(Data.starter(MINE))); link.open(); }
  function letGo() { for (const k of st.down) { player.key(k, false); show.down.delete(k); } st.down.clear(); }
  function greet() {
    st.hi = Date.now(); link.raw("\n"); send({ cmd: "hello", open: false });
    if (st.testing) send({ cmd: "test", on: true });
    syncShow(); sent = null;
    if (dirty()) { push(); save(); } else send({ cmd: "get" });
  }
  setInterval(() => { if (!st.on || !st.hi) return; if (Date.now() - st.hi > 20000 && !document.hidden) link.close(); else send({ cmd: "hello", open: false }); }, 3000);

  function received(word, rest) {
    const i = +rest;
    switch (word) {
      case "ready": letGo(); return greet();
      case "hi": st.hi = Date.now(); if (!(i >= 2) !== st.old) { st.old = !(i >= 2); drawStatus(); } return;
      case "down": if (i >= 0 && i < 16) { st.down.add(i); st.presses[i] = performance.now(); if (st.music) press(i, true); else if (st.testing) pick(i); } return;
      case "up": st.down.delete(i); if (st.music) press(i, false); return;
      case "open": { let a = {}; try { a = JSON.parse(rest); } catch { /* cut short */ } if (a.type === "music") setMusic(true, a.name); return; }
      case "layer": if (st.cfg.layers[i] && st.layer !== i) { st.layer = i; draw(); } return;
      case "cfg": arriving = [rest]; return;
      case "cfgl": arriving?.push(rest); return;
      case "cfgend": if (arriving) { const [head, ...layers] = arriving; arriving = null; arrived(head, layers); } return;
      case "crc": return confirm(i);
      case "music": return rest === "off" ? setMusic(false) : choose("kit", Sounds.KITS[(Sounds.KITS.findIndex(k => k.id === tune.kit) + 1) % Sounds.KITS.length].id);
      case "error":
        if (/MemoryError/.test(rest)) { sent = null; st.saving = "failed"; say("This layout is too big for the pad's memory. Remove a layer, or shorten some macros."); }
        else if (/No keycode available/.test(rest)) say("That text has a character the pad can't type.");
        else if (/app running/.test(rest)) say("That key only works with the Mac app.");
        else if (/USB busy/.test(rest)) say("The computer wasn't ready for that key press.");
        else if (!/JSON/.test(rest)) say("A key's action didn't work: " + rest);
    }
  }
  function arrived(head, layers) {
    if (dirty()) return;
    try { st.cfg = Data.parse(JSON.stringify({ ...JSON.parse(head), layers: layers.map(l => JSON.parse(l)) })); } catch { return say("The pad's settings couldn't be read. Choose Starter layout from the menu to replace them."); }
    st.layer = min(st.layer, st.cfg.layers.length - 1); st.stored = text(); sent = Data.copy(st.cfg); st.loaded = true; draw();
  }

  // Sends the pad what changed since last time, or everything if that's simpler.
  function push() {
    clearTimeout(pushing);
    if (!st.on || !st.loaded) return;
    if (text().length > MAX_BYTES) { st.saving = "failed"; return say("This layout is too big for the pad's memory. Remove a layer, or shorten some macros."); }
    const c = st.cfg, j = JSON.stringify, was = sent; sent = Data.copy(c);
    if (was && was.layers.length === c.layers.length) {
      const changed = c.layers.flatMap((l, n) => l.keys.map((k, i) => j(k) === j(was.layers[n].keys[i]) ? null : [n, i])).filter(Boolean), names = c.layers.map(l => l.name);
      if (changed.length <= 16) { for (const [l, k] of changed) send({ cmd: "key", l, k, v: c.layers[l].keys[k] }); if (j(top(c)) !== j(top(was)) || j(names) !== j(was.layers.map(l => l.name))) send({ cmd: "set", top: top(c), names }); return; }
    }
    send({ cmd: "begin", top: top(c) }); for (const l of c.layers) send({ cmd: "part", layer: l }); send({ cmd: "end" }); send({ cmd: "layer", layer: st.layer });
  }

  // Writes the settings to the pad's drive, then asks the pad to confirm what it has stored.
  async function save() {
    clearTimeout(autosave);
    if (!st.on || !dirty() || st.saving === "saving" || text().length > MAX_BYTES) return;
    if (!st.demo && !drive.folder) return drawStatus();
    const t = text(); st.saving = "saving"; drawStatus();
    try { if (st.demo) link.write("config.json", t); else await drive.write("config.json", t); } catch { drive.folder = st.demo ? drive.folder : null; st.saving = "failed"; return drawStatus(); }
    checking = { text: t, crc: crc32(t), tries: 0 }; send({ cmd: "check" });
  }
  function confirm(crc) {
    const c = checking; if (!c) return;
    if (crc !== c.crc) {                                                      // the file can take a while to reach the pad
      if (++c.tries > 40) { checking = null; st.saving = "failed"; return drawStatus(); }
      return void setTimeout(() => send({ cmd: "check" }), 750);
    }
    checking = null; st.stored = c.text; st.saving = "";
    if (st.demo) link.write("config.bak", c.text); else drive.write("config.bak", c.text).catch(() => {});       // only now is it safe to replace the spare copy
    drawStatus(); if (dirty()) save();
  }
  async function chooseDrive() {
    try { if (!await drive.again(true)) await drive.choose(); st.saving = ""; save(); }
    catch (e) { if (e.name !== "AbortError") say(e.message === "wrong folder" ? "That isn't the pad. Choose the drive called CIRCUITPY." : "The browser couldn't open that drive. Try again."); }
    drawStatus();
  }

  // ---- Changing things

  function change(f, quiet) {
    const before = text(); f(st.cfg);
    if (text() === before) return;
    if (Date.now() - st.edited > 700) { st.undo.push([before, st.layer]); if (st.undo.length > 100) st.undo.shift(); }
    st.edited = Date.now(); st.note = "";
    clearTimeout(pushing); pushing = setTimeout(push, 120); clearTimeout(autosave); autosave = setTimeout(save, 1000);
    if (quiet) { drawKeys(); drawStatus(); drawTop(); } else draw();
  }
  function replace(cfg, layer) { st.cfg = cfg; st.layer = max(0, min(layer ?? st.layer, cfg.layers.length - 1)); st.edited = 0; st.step = null; push(); send({ cmd: "layer", layer: st.layer }); clearTimeout(autosave); autosave = setTimeout(save, 1000); draw(); }
  function load(cfg, layer) { st.undo.push([text(), st.layer]); replace(cfg, layer); }
  function undo() { const u = st.undo.pop(); if (u) replace(JSON.parse(u[0]), u[1]); }
  function pick(i) { st.key = i; st.step = null; st.record = null; draw(); }
  function say(note) { st.note = note; clearTimeout(noteTimer); noteTimer = setTimeout(() => { st.note = ""; drawStatus(); }, 9000); drawStatus(); }
  const slot = () => st.when === "hold" ? "hold" : st.when === "double" ? "double" : "tap";
  const action = () => { const a = keyNow()[slot()] || Data.NONE; return st.step === null ? a : a.steps?.[st.step] || a; };
  const setAction = a => change(() => { const k = keyNow(), s = slot(); if (st.step !== null) k[s].steps[st.step] = a; else if (s === "double" && a.type === "none") delete k.double; else k[s] = a; });
  const fresh = kind => ({ keys: { type: "keys", codes: Data.combo(system() === "mac" ? "Win+C" : "Ctrl+C").codes }, app: { type: "app", name: "" }, url: { type: "url", url: "https://" }, file: { type: "file", path: "" }, text: { type: "text", text: "", enter: false }, media: { type: "media", code: 0xCD },
    mouse: { type: "mouse", code: 1 }, layer: { type: "layer", layer: -1 }, macro: { type: "macro", steps: [] }, wait: { type: "wait", ms: 200 }, music: { type: "music" } })[kind] || { type: "none" };
  const summary = a => ({ none: () => "Nothing", keys: () => Data.describe(a.codes || [], system()), app: () => a.name || "App", url: () => { try { return new URL(a.url).host.replace(/^www\./, "") || a.url; } catch { return a.url || "Website"; } }, file: () => (a.path || "File").split(/[\\/]/).pop(), text: () => `“${a.text || ""}”`,
    media: () => Data.MEDIA.find(m => m[0] === a.code)?.[1] || "Media", mouse: () => Data.MOUSE.find(m => m[0] === a.code)?.[1] || "Mouse", layer: () => a.layer >= 0 ? "→ " + (st.cfg.layers[a.layer]?.name || "Layer " + (a.layer + 1)) : "Next layer", macro: () => (a.steps?.length || 0) + " steps",
    wait: () => `Wait ${a.ms || 0} ms`, shortcut: () => a.name || "Shortcut", music: () => a.name ? "♪ " + Sounds.named(a.name).name : "Music mode" })[a.type]?.() ?? "?";

  // ---- Music mode

  function setMusic(on, kit) {
    if (kit) choose("kit", kit);
    if (on === st.music) return;
    st.music = on; riff.forEach(clearTimeout); show.down.clear(); player.quiet();
    if (on) { st.testing = false; send({ cmd: "test", on: false }); st.tab = "Music"; player.start(); } else { send({ cmd: "music", on: false }); player.stop(); }
    syncShow(); draw();
  }
  const syncShow = () => { if (st.music) send({ cmd: "music", on: true, show: tune.show, colors: Sounds.named(tune.kit).colours.map(c => "#" + c.map(v => v.toString(16).padStart(2, "0")).join("")) }); };
  function press(i, down) { player.key(i, down); if (down) { show.down.add(i); show.press(i); } else show.down.delete(i); }
  function click(i, down) { press(i, down); if (down && st.music) send({ cmd: "hit", k: i }); $(`[data-key="${i}"]`).classList.toggle("down", down); }
  let riff = [];
  async function hello() {                                                    // a few notes, to show off a sound or a light show
    riff.forEach(clearTimeout); for (let i = 0; i < 16; i++) press(i, false);
    await player.start(); player.sound(Sounds.named(tune.kit), Player.RIFFS[tune.kit][0][1]);
    riff = Player.RIFFS[tune.kit].flatMap(([at, n, long]) => [setTimeout(() => click(Sounds.noteOf(n), true), 60 + at * 1000), setTimeout(() => click(Sounds.noteOf(n), false), 60 + (at + long) * 1000)]);
    if (!st.music) riff.push(setTimeout(() => { if (!st.music) player.stop(); }, 6500));
  }
  function choose(what, value) {
    const again = tune[what] === value; tune[what] = value;
    if (what === "beat" && value !== "off") tune.tempo = Player.BEATS.find(b => b.id === value).tempo;
    memory.set("music", tune); player.use({ kit: tune.kit, beat: tune.beat, tempo: tune.tempo, arp: tune.arp });
    if (what === "kit" || what === "show") { show.set(tune.show, Sounds.named(tune.kit).colours); if (!again) syncShow(); }
    if (what === "kit" || what === "show" && st.music) hello();
  }
  player.onbeat = () => { if (st.music) { send({ cmd: "beat" }); show.beat(); } };
  player.onhit = k => { if (st.music) { send({ cmd: "hit", k }); show.press(k); } };
  let lastLevels = "";
  setInterval(() => { if (!st.music || tune.show !== "equalizer") return; const v = player.levels(), s = v.join(); show.levels = v; if (s !== lastLevels) { lastLevels = s; send({ cmd: "eq", v }); } }, 40);

  // ---- Colors

  const rgb = h => { const n = parseInt(h.slice(1), 16); return [n >> 16 & 255, n >> 8 & 255, n & 255]; }, mix = (a, b, k) => a.map((v, i) => v + (b[i] - v) * k), css = c => `rgb(${c.map(v => Math.round(v)).join(" ")})`, BLACK = [0, 0, 0];
  const ink = c => { const [r, g, b] = c.map(v => { v /= 255; return v <= 0.04 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.2 ? "rgb(0 0 0 / .86)" : "#fff"; };
  const rainbow = h => { h = (h % 1 + 1) % 1 * 6; return [0, 4, 2].map(d => 255 * max(0, min(1, abs((h + d) % 6 - 3) - 1))); };
  // How a layout's lights look at a moment in time. The same as lights() in device/code.py.
  function light(i, base, effect, speed, now, presses) {
    const t = now * speed, step = i % 4 + (i >> 2);
    switch (effect) {
      case "off": return [30, 30, 30];
      case "breathe": return mix(base, BLACK, 0.45 - 0.45 * sin(t * 0.8));
      case "wave": return mix(base, BLACK, 0.45 - 0.45 * sin(t - step * 0.8));
      case "rainbow": return rainbow(t * 0.05 + step / 8);
      case "twinkle": return mix(base, BLACK, 0.45 - 0.45 * sin(t * (0.5 + i * 7 % 16 / 16) + i * 2.4));
      case "ripple": {
        let c = mix(base, BLACK, 0.6);
        for (const [p, at] of Object.entries(presses || {})) { const age = now - at / 1000; if (age < 0 || age > 1.2) continue; const gap = abs(hypot(i % 4 - p % 4, (i >> 2) - (p >> 2)) - age * (2 + speed)); if (gap < 1) c = mix(c, rgb(st.cfg.pressed), (1 - gap) * (1 - age / 1.2)); }
        return c;
      }
    }
    return base;
  }
  const lift = c => c.map(v => 255 * (0.12 + 0.88 * pow(v / 255, 0.55)));      // lights look much brighter than their numbers

  let last = 0, demos = {};
  function paint(ms) {
    requestAnimationFrame(paint);
    if (ms - last < 24 || document.hidden) return; last = ms;
    const keys = all("#keys .key"), c = st.cfg, now = calm.matches ? 0 : ms / 1000, layer = c.layers[st.layer];
    const shown = st.music ? (calm.matches ? Sounds.named(tune.kit).colours : show.colorsAt()) : null;
    keys.forEach((el, i) => {
      const down = st.down.has(i) || st.music && show.down.has(i), l = shown ? lift(shown[i]) : down ? rgb(c.pressed) : light(i, rgb(layer.keys[i].color), c.effect, c.speed, now, st.presses), face = shown ? l : mix(l, BLACK, down ? 0.08 : 0.3), key = css(face) + down;
      if (el.painted === key) return; el.painted = key;
      const strong = shown ? max(...shown[i]) / 255 : 0; el.classList.toggle("down", down);
      el.style.cssText = `--n:${el.style.getPropertyValue("--n")};--c:${css(face)};--l:${css(l)};--i:${ink(face)};--s:${shown ? 6 + 20 * strong : down ? 26 : 13}px;--o:${shown ? 90 * strong : down ? 100 : c.effect === "off" ? 0 : 25 + 40 * c.brightness / 31}%`;
    });
    for (const m of all("canvas[data-mini]", $("#panel"))) {
      const [kind, name] = m.dataset.mini.split(":"), g = m.getContext("2d"); let cs;
      if (kind === "theme") { if (m.done) continue; m.done = true; cs = Data.THEMES.find(t => t[0] === name)[1].map(rgb); }
      else if (kind === "effect") cs = Array.from({ length: 16 }, (_, i) => name === "off" ? [90, 90, 95] : light(i, rgb(layer.keys[i].color), name, c.speed, now, { 5: floor(now / 2) * 2000 }));
      else {
        const d = demos[name] ||= { show: new Show(name, Sounds.named(tune.kit).colours), turn: -1 }, colours = Sounds.named(tune.kit).colours, turn = floor(ms / 900); if (d.show.colours !== colours) d.show.set(name, colours);
        if (turn !== d.turn && !calm.matches) { d.turn = turn; d.show.press([9, 2, 4, 15, 6, 12, 1, 10][turn % 8]); if (turn % 2 === 0) d.show.beat(); }
        d.show.levels = [0, 1, 2, 3].map(k => floor(120 + 120 * sin(ms / 260 + k * 1.4))); cs = (calm.matches ? colours : d.show.colorsAt()).map(lift);
      }
      cs.forEach((v, i) => { g.fillStyle = css(v); g.fillRect(i % 4 * 13 + 1, (i >> 2) * 13 + 1, 10, 10); });
    }
  }

  // ---- Drawing the page

  document.body.insertAdjacentHTML("beforeend", `
    <header><img src="icon.png" alt="" onerror="this.remove()"><b>Macro Pad</b>
      <button class="tool" data-do="music" id="music">${icon("music")}<span>Music</span></button><button class="tool" data-do="test" id="test" title="Press keys on the pad to find them here, without running them">${icon("test")}<span>Test keys</span></button>
      <button class="tool" data-do="undo" id="undo" aria-label="Undo" title="Undo">${icon("undo")}</button>
      <details class="menu"><summary class="tool" aria-label="More">${icon("more")}</summary><div><button data-do="starter">Starter layout</button><button data-do="import">Open a layout file…</button><button data-do="export">Save a layout file</button><button data-do="leave" id="leave">Disconnect</button></div></details>
      <button class="tool main" data-do="connect" id="connect">${icon("plug")}<span>Connect</span></button></header>
    <main><section id="stage" aria-label="Your pad"><div id="layers"></div><div id="shell"><div id="keys"></div></div><div id="status" role="status"></div><div id="hello"></div></section>
      <aside><div id="tabs" class="seg" role="tablist"></div><div id="panel"></div></aside></main><dialog id="ideas" aria-label="Ready-made ideas"></dialog><input type="file" id="file" accept=".json,application/json" hidden>`);

  const tile = (what, arg, name, picture, on, title = "") => `<button class="tile" data-do="${what}" data-arg="${esc(arg)}" aria-pressed="${!!on}" title="${esc(title || name)}"><i>${picture}</i><span>${esc(name)}</span></button>`;
  const mini = what => `<canvas width="52" height="52" data-mini="${what}"></canvas>`, card = (title, ...inner) => `<section class="card">${title ? `<h2>${title}</h2>` : ""}${inner.join("")}</section>`, note = (t, warn) => `<p${warn ? ' class="warn"' : ""}>${t}</p>`;
  const toggle = (label, name, on) => `<div class="row"><label for="${name}">${label}</label><input type="checkbox" id="${name}" data-set="${name}"${on ? " checked" : ""}></div>`;
  const slider = (label, name, value, from, to, step = 1, shown = "") => `<div><div class="row"><label for="${name}">${label}</label><span id="${name}-is">${shown}</span></div><input type="range" id="${name}" data-set="${name}" min="${from}" max="${to}" step="${step}" value="${value}" style="--p:${(value - from) / (to - from) * 100}%"></div>`;
  const swatches = (what, now) => `<div class="swatches">${Data.SWATCHES.map(c => `<button data-do="${what}" data-arg="${c}" aria-label="Color ${c}" aria-pressed="${now === c}" style="background:${c}"></button>`).join("")}<input type="color" data-set="${what}" value="${now.toLowerCase()}" aria-label="Any color"></div>`;
  const seg = (what, now, list) => `<div class="seg">${list.map(([v, n]) => `<button data-do="${what}" data-arg="${v}" aria-pressed="${String(v) === String(now)}">${n}</button>`).join("")}</div>`;

  function drawTop() {
    $("#music").setAttribute("aria-pressed", st.music); $("#test").setAttribute("aria-pressed", st.testing); $("#test").disabled = !st.on; $("#undo").disabled = !st.undo.length; $("#connect").hidden = st.on && !st.demo; $("#leave").hidden = !st.on;
  }
  function drawKeys() {
    const c = st.cfg, l = c.layers[st.layer];
    $("#layers").innerHTML = c.layers.map((x, i) => `<button data-do="layer" data-arg="${i}" aria-pressed="${i === st.layer}">${esc(x.name)}</button>`).join("") + (c.layers.length < MAX_LAYERS ? `<button data-do="addlayer" aria-label="Add a layer" title="Add a layer: another full set of 16 keys">+</button>` : "");
    $("#layers").style.opacity = st.music ? 0.4 : ""; $("#stage").style.setProperty("--glow", st.music ? css(Sounds.named(tune.kit).colours[6]) : l.keys[st.key].color);
    if (!$("#keys").children.length) $("#keys").innerHTML = Array.from({ length: 16 }, (_, i) => `<button class="key" data-key="${i}"></button>`).join("");
    const kit = Sounds.named(tune.kit);
    all("#keys .key").forEach((el, i) => {
      const k = l.keys[i]; let inside, label;
      if (st.music) { label = kit.labels[Sounds.noteOf(i)]; inside = `<span>${esc(label)}</span>`; el.className = "key note"; el.style.setProperty("--n", min(4.3, 27 / label.length).toFixed(2)); }
      else {
        const a = k.tap, words = a.type === "keys" ? Data.describe(a.codes || [], system()) : "", more = [k.double && ["<b>2×</b> ", k.double], k.hold.type !== "none" && [icon("hold") + " ", k.hold]].filter(Boolean);
        label = k.name || (a.type === "none" ? "" : summary(a)); el.className = "key";
        inside = `<span class="big" style="--z:${words ? min(5, 29 / words.length).toFixed(2) : 5}">${words ? esc(words) : a.type === "none" ? '<span style="opacity:.35">+</span>' : icon(a.type === "media" ? Data.MEDIA.find(m => m[0] === a.code)?.[2] : a.type === "mouse" ? Data.MOUSE.find(m => m[0] === a.code)?.[2] : a.type)}</span>` + (label && label !== words ? `<span class="name">${esc(label)}</span>` : "") + more.map(([w, x]) => `<span class="more">${w}${esc(summary(x))}</span>`).join("");
      }
      if (el.inside !== inside) { el.inside = inside; el.innerHTML = inside; }
      el.setAttribute("aria-label", `Key ${i + 1}${label ? ", " + label : ""}`); el.setAttribute("aria-pressed", !st.music && i === st.key); el.title = label; el.painted = null;
    });
  }
  function drawStatus() {
    const button = (what, name) => ` <button class="btn" data-do="${what}">${name}</button>`, change = dirty(), kit = Sounds.named(tune.kit).name; let s;
    if (st.note) s = `<span class="warn">${esc(st.note)}</span>`;
    else if (!st.on) s = change ? `<span>The pad is unplugged. Your changes will be sent when it's back.</span>` : "<span>Not connected</span>";
    else if (st.old) s = `<span class="warn">This pad has older software, so some things won't work. Run the installer again to update it.</span>`;
    else if (st.music) s = `<span>Music mode: ${esc(kit)}. ${st.demo ? "Click the keys to play" : "Hold all 4 corner keys to stop"}</span>`;
    else if (st.testing) s = "<span>Test mode: press a key to find it. Actions are paused</span>";
    else if (st.loaded && st.cfg.system !== MINE && !st.asked) s = `<span class="warn">This pad is set up for ${MINE === "mac" ? "Windows" : "a Mac"}.</span>${button("convert", MINE === "mac" ? "Switch it to Mac" : "Switch it to Windows")}${button("keep", "Leave it")}`;
    else if (st.demo) s = `<span>Trying it out. Nothing is connected</span>`;
    else if (st.saving === "failed") s = `<span class="warn">Not saved.</span>${button(drive.folder ? "save" : "drive", drive.folder ? "Save again" : "Choose the pad's drive")}`;
    else if (change && !drive.folder && Drive.supported) s = `<span class="warn">Working on your pad, but not saved yet.</span>${button("drive", "Choose the pad's drive")}`;
    else if (change && !Drive.supported) s = `<span class="warn">This browser can't save to the pad. Use Edge or Chrome.</span>`;
    else s = !st.loaded ? "<span>Reading your pad…</span>" : change ? "<span>Saving…</span>" : `<span class="good">${icon("ok")}</span><span>Saved to pad</span>`;
    if ($("#status").inside !== s) { $("#status").inside = s; $("#status").innerHTML = s; }
    const welcome = $("#hello"); welcome.hidden = st.on || st.loaded;
    if (!welcome.hidden && !welcome.innerHTML) welcome.innerHTML = PadLink.supported ? `<div><h1>Plug in your macro pad</h1><p>Then click Connect and pick it from the list. It shows up as a Pico or a CircuitPython device.</p><button class="tool main go" data-do="connect">${icon("plug")} Connect</button><button class="tool go" data-do="demo">Try it without a pad</button></div>`
      : `<div><h1>Open this page in Edge or Chrome</h1><p>This browser can't talk to USB devices. Microsoft Edge comes with every Windows PC.</p><button class="tool go" data-do="demo">Try it without a pad</button></div>`;
  }
  function drawTabs() { $("#tabs").innerHTML = ["Key", "Lights", "Music", "Pad"].map(t => `<button role="tab" data-do="tab" data-arg="${t}" aria-selected="${t === st.tab}">${t}</button>`).join(""); }
  function drawPanel() { const p = $("#panel"), y = p.scrollTop; p.innerHTML = ({ Key: keyPanel, Lights: lightsPanel, Music: musicPanel, Pad: padPanel })[st.tab](); p.scrollTop = y; }
  function draw() { drawTop(); drawKeys(); drawStatus(); drawTabs(); drawPanel(); }

  function keyPanel() {
    const k = keyNow(), dark = mix(rgb(k.color), BLACK, 0.3), a = st.step === null ? action() : keyNow()[slot()];
    return card("", `<div class="head"><div class="chip" style="background:${css(dark)};color:${ink(dark)}">${st.key + 1}</div><div><label for="name">Key ${st.key + 1}</label><input type="text" id="name" data-set="name" value="${esc(k.name)}" placeholder="${esc(summary(k.tap))}" maxlength="30" autocomplete="off"></div></div>`, swatches("color", k.color), `<div class="btns"><button class="btn" data-do="colorrow">Color whole row</button><button class="btn" data-do="colorall">Color every key</button></div>`)
      + card("", seg("when", st.when, [["tap", "Tap"], ["double", "Double tap"], ["hold", "Hold"]]), `<button class="btn wide" data-do="ideas">${icon("star")} Ready-made ideas</button>`, `<div class="tiles">${KINDS.map(([v, n]) => tile("kind", v, n, icon(v), a.type === v)).join("")}</div>`, editor(a),
        st.when === "hold" && ["keys", "media", "text", "mouse"].includes(a.type) ? toggle("Repeat while held", "repeat", a.repeat) : "", k.double ? note("A tap waits a moment on this key, in case a second one follows.") : k.hold.type !== "none" ? note("Because this key has a hold action, its tap action runs when you let go.") : "");
  }
  function editor(a) {
    const win = system() === "windows", field = (name, hint, type = "text") => `<input type="${type}" data-set="a.${name}" value="${esc(a[name])}" placeholder="${esc(hint)}" aria-label="${esc(hint)}" autocomplete="off" spellcheck="false">`, grid = (list) => `<div class="tiles">${list.map(([c, n, i]) => tile("code", c, n, icon(i), a.code === c)).join("")}</div>`;
    switch (a.type) {
      case "none": return note(st.when === "tap" ? "No action here. Pick one above." : "No extra action. Pick one above to add it.");
      case "keys": { const codes = a.codes || [], main = codes.find(c => !Data.isMod(c)) || 0; return `<button class="record${st.record ? " on" : ""}" data-do="record">${st.record ? "<span>Press the shortcut…</span>" : Data.parts(codes, system()).map(p => `<kbd>${esc(p)}</kbd>`).join("") || "<span>Click, then press the shortcut</span>"}<span class="dot"></span></button>
        <div class="row mods"><div class="btns">${Data.MODS[system()].map(([c, n]) => `<button data-do="mod" data-arg="${c}" aria-pressed="${codes.includes(c)}">${n}</button>`).join("")}</div><select data-set="mainkey" aria-label="Key"><option value="0">No key</option>${Data.KEYS.map(k => `<option value="${k[0]}"${k[0] === main ? " selected" : ""}>${esc(k[win ? 1 : 2])}</option>`).join("")}</select></div>${st.record ? note("Some shortcuts belong to your computer or browser and can't be recorded. Use the buttons for those.") : ""}`; }
      case "app": return field("name", win ? "App name, such as Notepad" : "App name, such as Safari") + note(win ? "The pad opens the Start menu, types this name and presses Enter." : "The pad opens Spotlight, types this name and presses Return.");
      case "url": return field("url", "https://example.com", "url") + note(win ? "Opens in your usual browser, through the Run box." : "The pad types this into Spotlight.");
      case "file": return field("path", win ? "C:\\Users\\me\\Documents" : "Path to a file or folder") + (win ? note("Paste the full path of a file, folder or program. In File Explorer, right-click it and choose Copy as path.") : note("On a Mac, files need the Mac app.", true));
      case "text": return `<textarea data-set="a.text" placeholder="Text to type" aria-label="Text to type">${esc(a.text)}</textarea>${toggle("Press Enter after", "enter", a.enter)}${/^[\x00-\x7f]*$/.test(a.text || "") ? "" : note("The pad can only type plain US keyboard characters, so accents and emoji won't work.", true)}${note("Stored unprotected on the pad, so don't put passwords here.")}`;
      case "media": return grid(Data.MEDIA.slice(0, system() === "mac" || a.code >= 0x6F && a.code <= 0x70 ? 8 : 6)); case "mouse": return grid(Data.MOUSE) + note("Clicks happen wherever the pointer is.");
      case "layer": return `<div class="row"><label for="goto">Go to</label><select id="goto" data-set="goto"><option value="-1">Next layer</option>${st.cfg.layers.map((l, i) => `<option value="${i}"${a.layer === i ? " selected" : ""}>${esc(l.name)}</option>`).join("")}</select></div>${toggle("Only while held", "momentary", a.momentary)}${st.cfg.layers.length === 1 ? note("There's only one layer so far. Add another with + above the pad.") : ""}`;
      case "music": return `<div class="row"><label for="sound">Sound</label><select id="sound" data-set="sound"><option value="">Last one used</option>${Sounds.KITS.map(k => `<option value="${k.id}"${a.name === k.id ? " selected" : ""}>${k.name}</option>`).join("")}</select></div>${note("Turns the keys into an instrument while this page is open. Hold all 4 corner keys to get your shortcuts back.")}`;
      case "shortcut": return note("Apple Shortcuts only run with the Mac app.", true);
      case "wait": return `<div class="row"><label for="ms">Wait (milliseconds)</label><input type="number" id="ms" data-set="ms" value="${+a.ms || 0}" min="50" max="10000" step="50"></div>`;
      case "macro": return (a.steps || []).map((s, i) => `<div class="step"><span>${i + 1}. ${esc(summary(s))}</span><button data-do="stepup" data-arg="${i}" aria-label="Move up"${i ? "" : " disabled"}>${icon("up")}</button><button data-do="stepedit" data-arg="${i}" aria-label="Edit step">${icon("edit")}</button><button data-do="stepdrop" data-arg="${i}" aria-label="Delete step">${icon("bin")}</button></div>${st.step === i ? `<div class="in">${editor(s)}</div>` : ""}`).join("")
        + `<select data-set="addstep" aria-label="Add a step"><option value="">Add a step…</option>${[...KINDS.filter(k => !["macro", "none", "layer", "music"].includes(k[0])), ["wait", "Wait"]].map(([v, n]) => `<option value="${v}">${n}</option>`).join("")}</select>`;
    }
    return note("This page doesn't know this kind of action.");
  }
  function lightsPanel() {
    const c = st.cfg, layer = c.layers[st.layer];
    return card("Effect", `<div class="tiles">${Data.EFFECTS.map(([v, n]) => tile("effect", v, n, mini("effect:" + v), c.effect === v)).join("")}</div>`, slider("Brightness", "brightness", c.brightness, 1, 31), ["static", "off"].includes(c.effect) ? "" : slider("Speed", "speed", c.speed, 1, 10, 0.1))
      + card("Themes", `<div class="tiles">${Data.THEMES.map(([n, cs]) => tile("theme", n, n, mini("theme:" + n), layer.keys.every((k, i) => k.color === cs[i]))).join("")}</div>`, note("A theme recolors all 16 keys on this layer. Undo brings your colors back."))
      + card("When a key is pressed", swatches("pressed", c.pressed), toggle("Fade back slowly", "fade", c.fade)) + card("Sleep", `<div class="row"><label for="sleep">Turn lights off after</label><select id="sleep" data-set="sleep">${[0, 1, 5, 10, 30, 60].map(m => `<option value="${m}"${+c.sleep_min === m ? " selected" : ""}>${m ? m + " min" : "Never"}</option>`).join("")}</select></div>`);
  }
  function musicPanel() {
    const kit = Sounds.named(tune.kit), g = kit.colours;
    return card("", `<div class="head"><div class="chip" style="color:#fff;background:linear-gradient(45deg,${css(g[12])},${css(g[6])},${css(g[3])})">${icon("music")}</div><div><b>Music mode</b><p>${st.music ? "Playing " + esc(kit.name) : "Turn your keys into an instrument"}</p></div><input type="checkbox" data-set="music" aria-label="Music mode"${st.music ? " checked" : ""}></div>`,
        st.music ? note("On the pad, hold all 4 corner keys to get your shortcuts back, or the 4 middle keys for the next sound.") : note("Your shortcuts pause while it's on, and come back when you turn it off. Keep this page open."))
      + card("Sound", `<div class="tiles">${Sounds.KITS.map(k => tile("kit", k.id, k.name, k.icon, tune.kit === k.id, `Pick ${k.name}, or click it again to hear it`)).join("")}</div>`, slider("Volume", "volume", tune.volume, 0, 1, 0.01))
      + card("Light show", `<div class="tiles">${Show.LIST.map(([v, n]) => tile("show", v, n, mini("show:" + v), tune.show === v)).join("")}</div>`)
      + card("Beat", `<div class="tiles">${Player.BEATS.map(b => tile("beat", b.id, b.name, b.icon, tune.beat === b.id)).join("")}</div>`, tune.beat !== "off" || tune.arp ? slider("Speed", "tempo", tune.tempo, 60, 180, 1, tune.tempo) : "", toggle("Arpeggio", "arp", tune.arp), note(st.music ? "With Arpeggio on, hold a few keys and they play one after another, in time." : "Drums play along while Music mode is on."));
  }
  function padPanel() {
    const c = st.cfg;
    return card("Computer", seg("system", system(), [["windows", "Windows"], ["mac", "Mac"]]), note("Changes your shortcuts to suit, such as Ctrl+C and ⌘C, and how the pad opens apps. Undo brings them back."))
      + card("This layer", `<input type="text" data-set="layername" value="${esc(c.layers[st.layer].name)}" aria-label="Layer name" maxlength="30">`, `<div class="btns"><button class="btn" data-do="droplayer"${c.layers.length === 1 ? " disabled" : ""}>Delete this layer</button></div>`)
      + card("Direction", seg("rotate", c.rotate, [[0, "0°"], [1, "90°"], [2, "180°"], [3, "270°"]]), note("Rotate if the keys here don't match how the pad sits on your desk."))
      + card("Timing", `<div class="row"><label for="hold">Count as a hold after (ms)</label><input type="number" id="hold" data-set="hold_ms" value="${c.hold_ms}" min="150" max="1500" step="50"></div>`, `<div class="row"><label for="spot">Wait before typing a name (ms)</label><input type="number" id="spot" data-set="spotlight_ms" value="${c.spotlight_ms}" min="100" max="2000" step="50"></div>`, note(`Raise the second one if the pad types before the ${system() === "mac" ? "Spotlight" : "Start"} box is ready.`))
      + card("Saving", note(drive.folder ? "Changes save to the pad by themselves." : "Choose the pad's drive once, called CIRCUITPY, and changes will save by themselves."), `<div class="btns"><button class="btn" data-do="drive">${drive.folder ? "Choose another drive" : "Choose the pad's drive"}</button></div>`);
  }
  function drawIdeas(search = "") {
    const list = Data.ideas(system()).filter(i => (i.group + " " + i.name).toLowerCase().includes(search.toLowerCase())); let group = "";
    $("#ideas .list").innerHTML = list.map(i => (i.group !== group ? `<h3>${group = i.group}</h3>` : "") + `<button data-idea="${esc(i.group + "|" + i.name)}">${esc(i.name)}<small>${i.action.type === "keys" ? esc(Data.describe(i.action.codes, system())) : ""}</small></button>`).join("") || note("Nothing matches");
  }

  // ---- What the buttons do

  const row = i => i >> 2, codesOf = () => [...(action().codes || [])];
  const DO = {
    connect: () => connect(), demo, leave: () => link?.close(), undo, test: () => { st.testing = !st.testing; if (st.testing) setMusic(false); send({ cmd: "test", on: st.testing }); draw(); }, music: () => setMusic(!st.music),
    starter: () => load(Data.starter(system()), 0), import: () => $("#file").click(), save: () => { st.saving = ""; save(); }, drive: chooseDrive, tab: t => { st.tab = t; draw(); },
    export: () => { const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([JSON.stringify(st.cfg, null, 1)], { type: "application/json" })); a.download = "Macro Pad layout.json"; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000); },
    convert: () => { load(Data.convert(st.cfg, MINE)); say(`Switched to ${MINE === "mac" ? "Mac" : "Windows"} shortcuts. Undo brings the old ones back.`); }, keep: () => { st.asked = true; drawStatus(); }, system: s => { if (s !== system()) { st.asked = true; load(Data.convert(st.cfg, s)); } },
    layer: i => { st.layer = +i; st.step = null; send({ cmd: "layer", layer: st.layer }); draw(); }, addlayer: () => { const c = Data.copy(st.cfg); c.layers.push(Data.layer("Layer " + (c.layers.length + 1))); load(c, c.layers.length - 1); },
    droplayer: () => {
      const c = Data.copy(st.cfg), n = st.layer; if (c.layers.length < 2) return; c.layers.splice(n, 1);
      const fix = a => { if (a?.type === "layer" && a.layer >= 0) a.layer = a.layer === n ? -1 : a.layer > n ? a.layer - 1 : a.layer; (a?.steps || []).forEach(fix); }; for (const l of c.layers) for (const k of l.keys) [k.tap, k.hold, k.double].forEach(fix); load(c, max(0, n - 1));
    },
    color: c => change(() => { keyNow().color = c; }), pressed: c => change(x => { x.pressed = c; }), colorrow: () => change(x => x.layers[st.layer].keys.forEach((k, i) => { if (row(i) === row(st.key)) k.color = keyNow().color; })), colorall: () => change(x => x.layers[st.layer].keys.forEach(k => { k.color = keyNow().color; })),
    when: w => { st.when = w; st.step = null; st.record = null; drawPanel(); }, kind: k => { if (st.step !== null) st.step = null; if ((keyNow()[slot()]?.type || "none") !== k) { if (st.when === "tap") keyNow().name = ""; setAction(fresh(k)); } },
    code: c => setAction({ ...action(), code: +c }), mod: c => { const codes = codesOf(), n = +c; setAction({ ...action(), codes: codes.includes(n) ? codes.filter(x => x !== n) : [...Data.MODS[system()].map(m => m[0]).filter(m => m === n || codes.includes(m)), ...codes.filter(x => !Data.isMod(x))] }); },
    record: () => { st.record = st.record ? null : true; drawPanel(); $("#panel .record")?.focus(); }, ideas: () => { const d = $("#ideas"); d.innerHTML = '<form method="dialog"><input type="search" placeholder="Search ready-made ideas" aria-label="Search"></form><div class="list"></div>'; drawIdeas(); d.showModal(); },
    stepup: i => change(() => { const s = keyNow()[slot()].steps; [s[i - 1], s[i]] = [s[i], s[i - 1]]; st.step = null; }), stepedit: i => { st.step = st.step === +i ? null : +i; st.record = null; drawPanel(); }, stepdrop: i => { st.step = null; change(() => keyNow()[slot()].steps.splice(i, 1)); },
    effect: e => change(c => { c.effect = e; }), theme: n => change(c => c.layers[st.layer].keys.forEach((k, i) => { k.color = Data.THEMES.find(t => t[0] === n)[1][i]; })), rotate: r => change(c => { c.rotate = +r; }), kit: k => { choose("kit", k); draw(); }, show: s => { choose("show", s); drawPanel(); }, beat: b => { choose("beat", b); drawPanel(); },
  };
  const number = (v, a, b) => max(a, min(b, Math.round(+v) || a)), field = (name, v) => change(() => { action()[name] = v; }, true);
  // Typing and sliding: these don't redraw the panel, or the cursor would jump.
  const SET = {
    name: v => change(() => { keyNow().name = v; }, true), color: v => { change(() => { keyNow().color = v.toUpperCase(); }, true); }, pressed: v => change(c => { c.pressed = v.toUpperCase(); }, true), layername: v => { if (v.trim()) change(c => { c.layers[st.layer].name = v; }, true); },
    brightness: v => change(c => { c.brightness = +v; }, true), speed: v => change(c => { c.speed = +v; }, true), fade: v => change(c => { c.fade = v; }, true), sleep: v => change(c => { c.sleep_min = +v; }, true), hold_ms: v => change(c => { c.hold_ms = number(v, 150, 1500); }, true), spotlight_ms: v => change(c => { c.spotlight_ms = number(v, 100, 2000); }, true),
    "a.name": v => field("name", v), "a.url": v => field("url", v.trim()), "a.path": v => field("path", v.trim().replace(/^"|"$/g, "")), "a.text": v => field("text", v.replace(/[“”]/g, '"').replace(/[‘’]/g, "'").replace(/[–—]/g, "-").replace(/…/g, "...").replace(/\r/g, "")),
    enter: v => field("enter", v), repeat: v => field("repeat", v), momentary: v => field("momentary", v), ms: v => field("ms", number(v, 50, 10000)), goto: v => field("layer", +v), sound: v => change(() => { if (v) action().name = v; else delete action().name; }, true),
    mainkey: v => setAction({ ...action(), codes: [...codesOf().filter(Data.isMod), ...(+v ? [+v] : [])] }), addstep: v => { if (v) change(() => { const s = keyNow()[slot()].steps; s.push(fresh(v)); st.step = s.length - 1; }); },
    music: v => setMusic(v), volume: v => { tune.volume = +v; memory.set("music", tune); player.setVolume(+v); }, tempo: v => { choose("tempo", +v); $("#tempo-is").textContent = v; }, arp: v => { choose("arp", v); drawPanel(); },
  };

  document.addEventListener("click", e => {
    const b = e.target.closest("[data-do]"), idea = e.target.closest("[data-idea]"), key = e.target.closest("[data-key]");
    if (b && !b.disabled) { b.closest("details")?.removeAttribute("open"); DO[b.dataset.do](b.dataset.arg); }
    else if (idea) { const i = Data.ideas(system()).find(i => i.group + "|" + i.name === idea.dataset.idea); $("#ideas").close(); st.step = null; if (st.when === "tap") keyNow().name = i.name; setAction(i.action); }
    else if (key && !st.music) pick(+key.dataset.key);
    if (!e.target.closest(".menu")) $(".menu").removeAttribute("open"); if (e.target.id === "ideas") e.target.close();
  });
  document.addEventListener("input", e => { const n = e.target.dataset?.set, r = e.target; if (r.type === "range") r.style.setProperty("--p", (r.value - r.min) / (r.max - r.min) * 100 + "%"); if (n) SET[n](e.target.type === "checkbox" ? e.target.checked : e.target.value); else if (e.target.closest("#ideas")) drawIdeas(e.target.value); });
  $("#ideas").addEventListener("submit", e => { e.preventDefault(); $("#ideas .list button")?.click(); });
  $("#file").addEventListener("change", async e => { const f = e.target.files[0]; e.target.value = ""; if (!f) return; try { load(Data.parse(await f.text()), 0); } catch { say("That file isn't a Macro Pad layout."); } });
  // Keys on the screen play while music mode is on.
  const held = new Map();
  $("#keys").addEventListener("pointerdown", e => { const k = e.target.closest("[data-key]"); if (k && st.music) { held.set(e.pointerId, +k.dataset.key); click(+k.dataset.key, true); } });
  for (const n of ["pointerup", "pointercancel"]) addEventListener(n, e => { if (held.has(e.pointerId)) { click(held.get(e.pointerId), false); held.delete(e.pointerId); } });
  addEventListener("keydown", e => {
    if (st.record) {
      if (["Control", "Shift", "Alt", "Meta", "AltGraph"].includes(e.key)) return e.preventDefault();
      const k = Data.KEYS.find(k => k[3] === e.code); if (!k) return; e.preventDefault(); e.stopPropagation(); st.record = null;
      return setAction({ ...action(), codes: [e.ctrlKey && 0xE0, e.metaKey && 0xE3, e.altKey && 0xE2, e.shiftKey && 0xE1, k[0]].filter(Boolean) });
    }
    const typing = /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement?.tagName) && document.activeElement.type !== "range" && document.activeElement.type !== "checkbox";
    if ((e.ctrlKey || e.metaKey) && !e.shiftKey && e.key.toLowerCase() === "z" && !typing) { e.preventDefault(); undo(); }
    const key = document.activeElement?.dataset?.key; if (st.music && key && !e.repeat && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); click(+key, true); setTimeout(() => click(+key, false), 250); }
  }, true);
  addEventListener("beforeunload", e => { if (st.on && !st.demo && dirty()) e.preventDefault(); });

  // A pad that was used here before connects by itself.
  if (PadLink.supported) { const back = async () => { const p = await PadLink.known(); if (p && !st.on) connect(p); }; back(); navigator.serial.addEventListener("connect", () => setTimeout(back, 1200)); }
  draw(); requestAnimationFrame(paint);
  if (query.has("demo")) demo();
  globalThis.App = { st, tune, show, player, drive, get link() { return link; }, DO, SET, setMusic, press: click, use };     // for the tests
})();
