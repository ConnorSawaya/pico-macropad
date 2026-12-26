"""Writes the starter config.json (python3 device/make_default.py)."""
import json, pathlib
CTRL, SHIFT, CMD = 0xE0, 0xE1, 0xE3
none = {"type": "none"}
def k(*c): return {"type": "keys", "codes": list(c)}
def m(c, **x): return dict({"type": "media", "code": c}, **x)
def a(n): return {"type": "app", "name": n}
def key(name, color, tap, hold=none): return {"name": name, "color": color, "tap": tap, "hold": hold}
B, P, G, O = "#003CFF", "#A000FF", "#00C828", "#FF5A00"
L = lambda c: 4 + ord(c) - ord("a")
keys = [
    key("Copy", B, k(CMD, L("c")), k(CMD, L("x"))),
    key("Paste", B, k(CMD, L("v")), k(CMD, 0x2B)),
    key("Undo", B, k(CMD, L("z")), k(CMD, SHIFT, L("z"))),
    key("Screenshot", B, k(CMD, SHIFT, 0x21), k(CTRL, CMD, L("q"))),
    key("Previous", P, m(0xB6), m(0xEA, repeat=True)),
    key("Play / Pause", P, m(0xCD)),
    key("Next", P, m(0xB5), m(0xE9, repeat=True)),
    key("Mute", P, m(0xE2)),
    key("Brave", G, a("Brave Browser")), key("Ghostty", G, a("Ghostty")),
    key("Claude", G, a("Claude")), key("VS Code", G, a("Visual Studio Code")),
    key("Save", O, k(CMD, L("s"))), key("Find", O, k(CMD, L("f"))),
    key("Comment", O, k(CMD, 0x38)), key("Run", O, k(CMD, L("r"))),
]
cfg = {"version": 1, "brightness": 6, "effect": "static", "speed": 4, "fade": True, "pressed": "#FFFFFF",
       "sleep_min": 0, "hold_ms": 400, "spotlight_ms": 700, "rotate": 0, "natural": True,
       "layers": [{"name": "Main", "keys": keys}]}
pathlib.Path(__file__).with_name("config.json").write_text(json.dumps(cfg, indent=1))
