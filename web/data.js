// What the pad understands: key codes and their names, ready-made shortcuts, themes and the starter layouts.
(() => {
  "use strict";
  const CTRL = 0xE0, SHIFT = 0xE1, ALT = 0xE2, WIN = 0xE3;                   // WIN is the Command key on a Mac
  const MODS = { windows: [[CTRL, "Ctrl"], [WIN, "Win"], [ALT, "Alt"], [SHIFT, "Shift"]], mac: [[CTRL, "⌃"], [ALT, "⌥"], [SHIFT, "⇧"], [WIN, "⌘"]] };
  // code, name on Windows, name on a Mac, the browser's name for it
  const KEYS = [
    ..."ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("").map((c, i) => [4 + i, c, c, "Key" + c]), ..."1234567890".split("").map((c, i) => [0x1E + i, c, c, "Digit" + c]),
    [0x28, "Enter", "Return", "Enter"], [0x29, "Esc", "Esc", "Escape"], [0x2A, "Backspace", "Delete", "Backspace"], [0x2B, "Tab", "Tab", "Tab"], [0x2C, "Space", "Space", "Space"],
    [0x2D, "-", "-", "Minus"], [0x2E, "=", "=", "Equal"], [0x2F, "[", "[", "BracketLeft"], [0x30, "]", "]", "BracketRight"], [0x31, "\\", "\\", "Backslash"], [0x33, ";", ";", "Semicolon"],
    [0x34, "'", "'", "Quote"], [0x35, "`", "`", "Backquote"], [0x36, ",", ",", "Comma"], [0x37, ".", ".", "Period"], [0x38, "/", "/", "Slash"],
    [0x4F, "→", "→", "ArrowRight"], [0x50, "←", "←", "ArrowLeft"], [0x51, "↓", "↓", "ArrowDown"], [0x52, "↑", "↑", "ArrowUp"],
    [0x4A, "Home", "Home", "Home"], [0x4D, "End", "End", "End"], [0x4B, "Page Up", "Page Up", "PageUp"], [0x4E, "Page Down", "Page Down", "PageDown"], [0x4C, "Delete", "Fwd Delete", "Delete"],
    [0x49, "Insert", "Insert", "Insert"], [0x46, "Print Screen", "Print Screen", "PrintScreen"], ...Array.from({ length: 12 }, (_, i) => [0x3A + i, "F" + (i + 1), "F" + (i + 1), "F" + (i + 1)])];
  const MEDIA = [[0xCD, "Play / Pause", "play"], [0xB5, "Next track", "next"], [0xB6, "Previous track", "previous"], [0xE9, "Volume up", "louder"], [0xEA, "Volume down", "quieter"], [0xE2, "Mute", "mute"], [0x6F, "Brightness up", "sun"], [0x70, "Brightness down", "dim"]];
  const MOUSE = [[1, "Click", "mouse"], [8, "Double-click", "mouse"], [2, "Right-click", "mouse"], [4, "Middle click", "mouse"], [16, "Scroll up", "up"], [32, "Scroll down", "down"]];
  const isMod = c => c >= 0xE0 && c <= 0xE7, code = name => KEYS.find(k => k[1] === name)[0];
  const keyName = (c, system) => { const k = KEYS.find(k => k[0] === c); return k ? k[system === "mac" ? 2 : 1] : "?"; };
  const parts = (codes, system) => [...MODS[system].filter(m => codes.includes(m[0])).map(m => m[1]), ...codes.filter(c => !isMod(c)).map(c => keyName(c, system))];
  const describe = (codes, system) => parts(codes, system).join(system === "mac" ? "" : "+") || "No keys";
  // "Ctrl+Shift+Esc" to codes
  const combo = text => ({ type: "keys", codes: text.replace("++", "+plus").split("+").map(p => ({ Ctrl: CTRL, Shift: SHIFT, Alt: ALT, Win: WIN })[p] ?? code(p)) });
  const media = c => ({ type: "media", code: c }), app = name => ({ type: "app", name });

  const IDEAS = {
    windows: {
      "Windows": { "Start menu": "Win", "Switch app": "Alt+Tab", "Task View": "Win+Tab", "Show desktop": "Win+D", "File Explorer": "Win+E", "Settings": "Win+I", "Lock the PC": "Win+L", "Clipboard history": "Win+V", "Emoji picker": "Win+.", "Run box": "Win+R", "Task Manager": "Ctrl+Shift+Esc", "Close window": "Alt+F4", "Window to the left": "Win+←", "Window to the right": "Win+→", "Maximize": "Win+↑", "Minimize": "Win+↓", "Next desktop": "Ctrl+Win+→", "Previous desktop": "Ctrl+Win+←", "New desktop": "Ctrl+Win+D" },
      "Screenshots": { "Pick an area": "Win+Shift+S", "Whole screen to a file": "Win+Print Screen", "Copy this window": "Alt+Print Screen" },
      "Editing": { "Copy": "Ctrl+C", "Cut": "Ctrl+X", "Paste": "Ctrl+V", "Paste plain text": "Ctrl+Shift+V", "Undo": "Ctrl+Z", "Redo": "Ctrl+Y", "Select all": "Ctrl+A", "Find": "Ctrl+F", "Save": "Ctrl+S", "Bold": "Ctrl+B", "Italic": "Ctrl+I", "Print": "Ctrl+P" },
      "Browser": { "New tab": "Ctrl+T", "Reopen closed tab": "Ctrl+Shift+T", "Private window": "Ctrl+Shift+N", "Next tab": "Ctrl+Tab", "Previous tab": "Ctrl+Shift+Tab", "Address bar": "Ctrl+L", "Reload": "Ctrl+R", "Back": "Alt+←", "Forward": "Alt+→", "Developer tools": "Ctrl+Shift+I", "Zoom in": "Ctrl+=", "Zoom out": "Ctrl+-", "Full screen": "F11" },
      "VS Code": { "Command palette": "Ctrl+Shift+P", "Open file by name": "Ctrl+P", "Terminal": "Ctrl+`", "Comment line": "Ctrl+/", "Format file": "Shift+Alt+F", "Start debugging": "F5", "Go to definition": "F12", "Search everywhere": "Ctrl+Shift+F", "Rename symbol": "F2", "Toggle sidebar": "Ctrl+B" },
      "Blender": { "Render image": "F12", "Search": "F3", "Edit mode": "Tab", "Move": "G", "Rotate": "R", "Scale": "S", "Duplicate": "Shift+D", "X-ray": "Alt+Z" },
      "KiCad PCB": { "Route track": "X", "Place via": "V", "Route differential pair": "6", "Next track width": "W", "Rotate": "R", "Flip to other side": "F", "Fill all zones": "B", "Properties": "E" },
    },
    mac: {
      "Mac": { "Spotlight": "Win+Space", "Mission Control": "Ctrl+↑", "Switch app": "Win+Tab", "Next desktop": "Ctrl+→", "Previous desktop": "Ctrl+←", "Hide app": "Win+H", "Minimize": "Win+M", "Close window": "Win+W", "Quit app": "Win+Q", "Full screen": "Ctrl+Win+F", "Lock screen": "Ctrl+Win+Q", "Emoji picker": "Ctrl+Win+Space", "App settings": "Win+," },
      "Screenshots": { "Whole screen": "Shift+Win+3", "Pick an area": "Shift+Win+4", "Record screen": "Shift+Win+5" },
      "Editing": { "Copy": "Win+C", "Cut": "Win+X", "Paste": "Win+V", "Undo": "Win+Z", "Redo": "Shift+Win+Z", "Select all": "Win+A", "Find": "Win+F", "Save": "Win+S", "Bold": "Win+B", "Italic": "Win+I", "Print": "Win+P" },
      "Browser": { "New tab": "Win+T", "Reopen closed tab": "Shift+Win+T", "Next tab": "Ctrl+Tab", "Previous tab": "Ctrl+Shift+Tab", "Address bar": "Win+L", "Reload": "Win+R", "Back": "Win+[", "Forward": "Win+]" },
    },
  };
  const ideas = system => [
    ...Object.entries(IDEAS[system]).flatMap(([group, list]) => Object.entries(list).map(([name, keys]) => ({ group, name, action: combo(keys) }))),
    { group: "Music mode", name: "Music mode", action: { type: "music" } },
    ...MEDIA.slice(0, 6).map(([c, name]) => ({ group: "Media", name, action: media(c) })), ...MOUSE.map(([c, name]) => ({ group: "Mouse", name, action: { type: "mouse", code: c } }))];

  // ---- Layouts

  const NONE = { type: "none" }, copy = x => JSON.parse(JSON.stringify(x));
  const key = (name, color, tap, hold = NONE) => ({ name, color, tap: copy(tap), hold: copy(hold) });
  const blank = () => key("", "#404040", NONE), layer = name => ({ name, keys: Array.from({ length: 16 }, blank) });
  const B = "#003CFF", P = "#A000FF", G = "#00C828", O = "#FF5A00", again = a => ({ ...a, repeat: true });
  const starter = system => {
    const win = system === "windows", c = (w, m) => combo(win ? w : m);
    return {
      version: 1, brightness: 6, effect: "static", speed: 4, fade: true, pressed: "#FFFFFF", sleep_min: 0, hold_ms: 400, spotlight_ms: 700, rotate: 0, natural: !win, system,
      layers: [{ name: "Main", keys: [
        key("Copy", B, c("Ctrl+C", "Win+C"), c("Ctrl+X", "Win+X")), key("Paste", B, c("Ctrl+V", "Win+V"), c("Win+V", "Win+Tab")), key("Undo", B, c("Ctrl+Z", "Win+Z"), c("Ctrl+Y", "Shift+Win+Z")), key("Screenshot", B, c("Win+Shift+S", "Shift+Win+4"), c("Win+L", "Ctrl+Win+Q")),
        key("Previous", P, media(0xB6), again(media(0xEA))), key("Play / Pause", P, media(0xCD)), key("Next", P, media(0xB5), again(media(0xE9))), key("Mute", P, media(0xE2)),
        ...(win ? [key("Files", G, combo("Win+E")), key("Edge", G, app("Microsoft Edge")), key("Notepad", G, app("Notepad")), key("Calculator", G, app("Calculator"))]
          : [key("Safari", G, app("Safari")), key("Finder", G, app("Finder")), key("Notes", G, app("Notes")), key("Calculator", G, app("Calculator"))]),
        key("Save", O, c("Ctrl+S", "Win+S")), key("Find", O, c("Ctrl+F", "Win+F")), key("Comment", O, c("Ctrl+/", "Win+/")), key("Run", O, c("F5", "Win+R"))] }],
    };
  };

  // Shortcuts that aren't simply Ctrl in place of Command, Mac first.
  const SWAPS = [["Shift+Win+3", "Win+Print Screen"], ["Shift+Win+4", "Win+Shift+S"], ["Ctrl+Shift+Win+4", "Win+Shift+S"], ["Shift+Win+5", "Win+Alt+R"], ["Ctrl+Win+Q", "Win+L"], ["Win+Tab", "Alt+Tab"], ["Win+`", "Alt+Tab"],
    ["Win+Space", "Win"], ["Win+Q", "Alt+F4"], ["Win+M", "Win+↓"], ["Win+H", "Win+↓"], ["Ctrl+↑", "Win+Tab"], ["Ctrl+→", "Ctrl+Win+→"], ["Ctrl+←", "Ctrl+Win+←"], ["Ctrl+Win+F", "F11"], ["Ctrl+Win+Space", "Win+."],
    ["Shift+Win+Z", "Ctrl+Y"], ["Alt+Win+Esc", "Ctrl+Shift+Esc"], ["Alt+Win+I", "Ctrl+Shift+I"], ["Win+[", "Alt+←"], ["Win+]", "Alt+→"], ["Alt+Shift+Win+V", "Ctrl+Shift+V"]].map(([m, w]) => [combo(m).codes, combo(w).codes]);
  const APPS = [["Brave Browser", "Brave"], ["Safari", "Microsoft Edge"], ["Finder", "File Explorer"], ["Ghostty", "Terminal"], ["System Settings", "Settings"], ["Notes", "Notepad"], ["Google Chrome", "Chrome"], ["TextEdit", "Notepad"]];
  const same = (a, b) => a.length === b.length && [...a].sort().join() === [...b].sort().join();
  // Changes a layout made for one kind of computer to suit the other.
  const convert = (config, system) => {
    const c = copy(config), win = system === "windows", from = win ? 0 : 1, to = 1 - from;
    const one = a => {
      if (!a) return;
      if (a.type === "keys") {
        const swap = SWAPS.find(s => same(s[from], a.codes));
        if (swap) a.codes = [...swap[to]];
        else if (a.codes.includes(win ? WIN : CTRL)) a.codes = [...new Set(a.codes.map(x => x === (win ? WIN : CTRL) ? (win ? CTRL : WIN) : x))];
      } else if (a.type === "app") { const s = APPS.find(s => s[from] === a.name); if (s) a.name = s[to]; }
      (a.steps || []).forEach(one);
    };
    for (const l of c.layers) for (const k of l.keys) { one(k.tap); one(k.hold); one(k.double); }
    c.system = system; c.natural = !win;
    return c;
  };

  // Forgiving, so older and hand-edited files still open. Throws if it isn't a layout at all.
  const parse = text => {
    const c = JSON.parse(text), base = starter("windows");
    if (!c || !Array.isArray(c.layers) || !c.layers.length) throw new Error("not a layout");
    const act = a => a && typeof a === "object" && typeof a.type === "string" ? a : copy(NONE), colour = (s, or) => /^#[0-9a-f]{6}$/i.test(s) ? s.toUpperCase() : or;
    const out = {};
    for (const [k, v] of Object.entries(base)) if (k !== "layers") out[k] = typeof c[k] === typeof v ? c[k] : v;
    if (!("system" in c)) out.system = "mac";
    out.pressed = colour(out.pressed, "#FFFFFF");
    out.layers = c.layers.map((l, n) => {
      if (!Array.isArray(l.keys) || l.keys.length !== 16) throw new Error("every layer needs 16 keys");
      return { name: String(l.name || "Layer " + (n + 1)), keys: l.keys.map(k => { const o = { name: String(k.name || ""), color: colour(k.color, "#404040"), tap: act(k.tap), hold: act(k.hold) }; if (k.double && k.double.type && k.double.type !== "none") o.double = act(k.double); return o; }) };
    });
    return out;
  };

  const rows = (...c) => Array.from({ length: 16 }, (_, i) => c[i >> 2]);
  const THEMES = [["Starter", rows("#003CFF", "#A000FF", "#00C828", "#FF5A00")], ["Sunset", rows("#FFB400", "#FF5A00", "#FF1E50", "#8C00C8")], ["Ocean", rows("#00FFC8", "#00B4FF", "#005AFF", "#1E00C8")], ["Forest", rows("#B4FF00", "#3CDC00", "#00A03C", "#007850")],
    ["Candy", rows("#FF0078", "#00D2FF", "#FF0078", "#00D2FF")], ["Ember", rows("#FF7800", "#FF3C00", "#FF0000", "#A00000")], ["Ice", rows("#FFFFFF", "#A0DCFF", "#50AAFF", "#1464FF")],
    ["Prism", Array.from({ length: 16 }, (_, i) => { const h = (i % 4 + (i >> 2)) / 7.5 * 6, p = d => Math.round(255 * Math.max(0, Math.min(1, Math.abs((h + d) % 6 - 3) - 1))); return "#" + [p(0), p(4), p(2)].map(v => v.toString(16).padStart(2, "0")).join("").toUpperCase(); })]];

  globalThis.Data = { MODS, KEYS, MEDIA, MOUSE, THEMES, NONE, isMod, keyName, parts, describe, combo, ideas, starter, layer, blank, convert, parse, copy,
    SWATCHES: ["#FF0000", "#FF5A00", "#FFC800", "#00C828", "#00D2C8", "#003CFF", "#A000FF", "#FF0078", "#FFFFFF", "#000000"],
    EFFECTS: [["static", "Solid"], ["breathe", "Breathe"], ["wave", "Wave"], ["rainbow", "Rainbow"], ["twinkle", "Twinkle"], ["ripple", "Ripple"], ["off", "Off"]] };
})();
