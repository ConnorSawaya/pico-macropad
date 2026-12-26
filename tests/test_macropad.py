"""Runs device/code.py on the Mac with fake hardware: python3 tests/test_macropad.py"""
import binascii, contextlib, copy, io, json, os, pathlib, sys, tempfile, types
from unittest.mock import MagicMock
ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
if not (ROOT / "vendor/hid").exists(): sys.exit("run vendor/get.sh first")
sys.path[:0] = [str(ROOT / "vendor/hid/adafruit-circuitpython-hid-py-6.1.10/lib"), str(ROOT / "device")]
os.chdir(tempfile.mkdtemp())

class Done(Exception): pass
clock, presses, sent, frames, serial, END = [0.0], [], [], [], [], 8
def sleep(s):
    clock[0] += s
    if clock[0] > END: raise Done
START = 0.0  # how long the pad has been plugged in, seconds
fake_time = types.SimpleNamespace(sleep=sleep, monotonic_ns=lambda: int((START + clock[0]) * 1e9))
class I2C:
    def __init__(s, *a, **k): pass
    def try_lock(s): return True
    glitch = ()
    def writeto_then_readfrom(s, addr, reg, buf):
        assert (addr, reg) == (0x20, b"\x00")
        if any(a <= clock[0] < b for a, b in I2C.glitch): raise OSError(5)
        v = 0
        for k, a, b in presses:
            if a <= clock[0] < b: v |= 1 << k
        v = ~v & 0xFFFF
        buf[0], buf[1] = v & 255, v >> 8
class SPI(I2C):
    def configure(s, **k): pass
    def write(s, f): frames.append((clock[0], bytes(f)))
class Console:
    unplug = 99
    connected = property(lambda s: clock[0] < s.unplug)
    buf = b""
    @property
    def in_waiting(s):
        while serial and serial[0][0] <= clock[0]: s.buf += serial.pop(0)[1]
        return min(len(s.buf), 50)  # arrives in pieces
    def read(s, n): out, s.buf = s.buf[:n], s.buf[n:]; return out
for n in ("board", "digitalio", "supervisor", "usb_hid"): sys.modules[n] = MagicMock()
con = Console()
sys.modules["usb_cdc"] = types.SimpleNamespace(console=con)
sys.modules["busio"] = types.SimpleNamespace(I2C=I2C, SPI=SPI)
def mod(name, **k): sys.modules[name] = types.SimpleNamespace(**k)
def write(t):
    if "é" in t: raise ValueError("no key for é")
    if t == "asleep": raise OSError("USB busy")
    sent.append(t)
mod("adafruit_hid.keyboard", Keyboard=lambda d: types.SimpleNamespace(send=lambda *k: sent.append(k), release_all=lambda: None))
mod("adafruit_hid.consumer_control", ConsumerControl=lambda d: types.SimpleNamespace(send=lambda c: sent.append(c)))
mod("adafruit_hid.mouse", Mouse=lambda d: types.SimpleNamespace(click=lambda b: sent.append(f"click{b}"), move=lambda wheel: sent.append(f"wheel{wheel}")))
mod("adafruit_hid.keyboard_layout_us", KeyboardLayoutUS=lambda k: types.SimpleNamespace(write=write))
SRC = compile((ROOT / "device/code.py").read_text(), "code.py", "exec")
DEFAULT = json.loads((ROOT / "device/config.json").read_text())
CMD, SPACE, ENTER = 0xE3, 0x2C, 0x28

def play(*p, cfg=DEFAULT, msgs=(), unplug=99):
    """Returns (things sent to the Mac, @@ lines)."""
    pathlib.Path("config.json").write_text(cfg if isinstance(cfg, str) else json.dumps(cfg))
    presses[:] = p; clock[0] = 0.0; sent.clear(); frames.clear()
    con.buf, con.unplug = b"", unplug
    serial[:] = [(t, (json.dumps(m) if isinstance(m, dict) else m).encode() + b"\n") for t, m in msgs]
    out = io.StringIO(); sys.modules["time"], real = fake_time, sys.modules["time"]
    try:
        with contextlib.redirect_stdout(out): exec(SRC, {})
    except Done: pass
    finally: sys.modules["time"] = real
    return list(sent), out.getvalue().splitlines()

def with_(tap=None, hold=None, n=0, **top):
    c = copy.deepcopy(DEFAULT); c.update(top)
    if tap: c["layers"][0]["keys"][n]["tap"] = tap
    if hold: c["layers"][0]["keys"][n]["hold"] = hold
    return c

def whole(cfg, t):
    """The messages that send a whole new layout."""
    top = {k: v for k, v in cfg.items() if k != "layers"}
    return [(t, {"cmd": "begin", "top": top})] + [(t, {"cmd": "part", "layer": l}) for l in cfg["layers"]] + [(t, {"cmd": "end"})]

def got(log):
    """The layout the pad reported in answer to "get"."""
    cfg = json.loads(next(l for l in log if l.startswith("@@cfg "))[6:])
    cfg["layers"] = [json.loads(l[7:]) for l in log if l.startswith("@@cfgl ")]
    assert "@@cfgend" in log
    return cfg

TAP, HOLD = (0, 1, 1.1), (0, 1, 3)
s, log = play(); assert s == [] and log == ["@@ready"] and len(frames) == 1
assert frames[0][1][4:8] == bytes((0xE6, 255, 60, 0)) and len(frames[0][1]) == 72
s, log = play(TAP); assert s == [(CMD, 6)] and log[1:] == ["@@down 0", "@@up 0"]
assert play(HOLD)[0] == [(CMD, 27)]
vol = play((6, 1, 2.5))[0]; assert set(vol) == {0xE9} and len(vol) > 5
assert play((8, 1, 1.1))[0] == [(CMD, SPACE), "Brave Browser", (ENTER,)]
none = {"type": "none"}
assert play(TAP, cfg=with_({"type": "text", "text": "hi", "enter": True}, none))[0] == ["hi", (ENTER,)]
macro = {"type": "macro", "steps": [{"type": "keys", "codes": [4]}, {"type": "wait", "ms": 500}, {"type": "url", "url": "a.com"}]}
assert play(TAP, cfg=with_(macro, none))[0] == [(4,), (CMD, SPACE), "a.com", (ENTER,)]
# a macro's pause doesn't hold up other keys or the app, and a failed step ends the macro
slow = with_({"type": "macro", "steps": [{"type": "wait", "ms": 3000}, {"type": "text", "text": "late"}]}, none)
s, log = play(TAP, (5, 2, 2.1), cfg=slow, msgs=[(2.5, {"cmd": "check"})]); assert s == [0xCD, "late"] and any(l.startswith("@@crc") for l in log)
assert play(TAP, cfg=with_({"type": "macro", "steps": [{"type": "text", "text": "é"}, {"type": "text", "text": "no"}]}, none))[0] == []
# bad actions are reported and the pad keeps working
s, log = play(TAP, (5, 3, 3.1), cfg=with_({"type": "text", "text": "é"}, none))
assert s == [0xCD] and any(l.startswith("@@error") for l in log)
# double tap: two quick taps, one tap, two slow taps, with and without a hold action
for hold in (none, {"type": "text", "text": "H"}):
    dbl = with_({"type": "text", "text": "1"}, hold); dbl["layers"][0]["keys"][0]["double"] = {"type": "text", "text": "2"}
    assert play((0, 1, 1.1), (0, 1.25, 1.35), cfg=dbl)[0] == ["2"]
    assert play(TAP, cfg=dbl)[0] == ["1"]
    assert play((0, 1, 1.1), (0, 2, 2.1), cfg=dbl)[0] == ["1", "1"]
    assert play((0, 1, 1.1), (0, 1.25, 1.35), (0, 1.5, 1.6), cfg=dbl)[0] == ["2", "1"]
    assert play(HOLD, cfg=dbl)[0] == (["1"] if hold is none else ["H"])
# a waiting tap runs before the next key, not after it
dbl["layers"][0]["keys"][0]["hold"] = none
assert play((0, 1, 1.1), (5, 1.2, 1.3), cfg=dbl)[0] == ["1", 0xCD]
# "only while held" can't work on a tap that waits for a hold: it does nothing, rather than getting stuck
late = with_({"type": "layer", "layer": 1, "momentary": True}); late["layers"] *= 2
assert "@@layer 1" not in play(TAP, cfg=late)[1]
for natural, up in ((False, "wheel3"), (True, "wheel-3")):
    assert play(TAP, cfg=with_({"type": "mouse", "code": 16}, none, natural=natural))[0] == [up]
for code, want in ((1, ["click1"]), (2, ["click2"]), (8, ["click1", "click1"]), (16, ["wheel3"]), (32, ["wheel-3"])):
    assert play(TAP, cfg=with_({"type": "mouse", "code": code}, none, natural=False))[0] == want
siri = with_({"type": "shortcut", "name": "Lights"}, none)
assert any(l.startswith("@@error") for l in play(TAP, cfg=siri)[1])
assert '@@open {"type": "shortcut", "name": "Lights"}' in play(TAP, cfg=siri, msgs=[(.5, {"cmd": "hello"})])[1]
# layers: toggle, and only while held
two = with_({"type": "layer", "layer": -1}, none); two["layers"].append(copy.deepcopy(DEFAULT["layers"][0]))
two["layers"][1]["keys"][5]["tap"] = {"type": "text", "text": "L2"}
s, log = play(TAP, (5, 2, 2.1), cfg=two); assert s == ["L2"] and "@@layer 1" in log
two["layers"][0]["keys"][0]["tap"] = {"type": "layer", "layer": 1, "momentary": True}
assert play((0, 1, 3), (5, 2, 2.1), (5, 4, 4.1), cfg=two)[0] == ["L2", 0xCD]
# two "only while held" layers, let go in either order, end up back at the start
tri = with_({"type": "layer", "layer": 1, "momentary": True}, none)
for _ in range(2): tri["layers"].append(copy.deepcopy(DEFAULT["layers"][0]))
tri["layers"][1]["keys"][1] = {"name": "", "color": "#000000", "tap": {"type": "layer", "layer": 2, "momentary": True}, "hold": none}
for a_up, b_up in ((3, 4), (4, 3)):
    log = play((0, 1, a_up), (1, 2, b_up), cfg=tri)[1]; assert [l for l in log if "layer" in l][-1] == "@@layer 0", log
# things that used to stop the pad for good: a sleeping Mac, a wiring glitch, junk on the serial line, a half-made key
s, log = play(TAP, (5, 3, 3.1), cfg=with_({"type": "text", "text": "asleep"}, none)); assert s == [0xCD] and any("USB busy" in l for l in log)
I2C.glitch = ((1.02, 1.06), (2, 2.5)); assert play((5, 1, 1.1), (5, 3, 3.1))[0] == [0xCD, 0xCD]; I2C.glitch = ()
class Raw(str):
    def encode(s): return b"\xff\xfe\x80"
s, log = play(TAP, msgs=[(.3, Raw())]); assert s == [(CMD, 6)] and any(l.startswith("@@error") for l in log)
half = copy.deepcopy(DEFAULT); del half["layers"][0]["keys"][0]["hold"]
s, log = play(TAP, msgs=whole(half, .3)); assert s == [(CMD, 6)] and any(l.startswith("@@error") for l in log)
s, log = play(TAP, msgs=[(.3, {"cmd": "key", "l": 0, "k": 0, "v": half["layers"][0]["keys"][0]})]); assert s == [(CMD, 6)] and any(l.startswith("@@error") for l in log)
# a new layout that stops half way (app quit): back to the stored one
s, log = play((0, 3, 3.1), msgs=whole(DEFAULT, .3)[:-1], unplug=1); assert s == [(CMD, 6)], s
# app commands
s, log = play(msgs=[(1, {"cmd": "get"})]); assert got(log) == DEFAULT
three = with_({"type": "text", "text": "live"}, none, brightness=20); three["layers"] = [three["layers"][0]] * 3
s, log = play((0, 4, 4.1), msgs=whole(three, 1) + [(2, {"cmd": "get"}), (2.5, {"cmd": "layer", "layer": 2})])
assert s == ["live"] and "@@ok" in log and got(log) == three and log[-3] == "@@layer 2"
# one key, or one setting, at a time
v = {"name": "x", "color": "#010203", "tap": {"type": "text", "text": "one"}, "hold": none}
s, log = play((3, 3, 3.1), msgs=[(1, {"cmd": "key", "l": 0, "k": 3, "v": v}), (2, {"cmd": "get"})])
assert s == ["one"] and got(log)["layers"][0]["keys"][3] == v and any(f[1][4 + 12:4 + 16] == bytes((0xE6, 3, 2, 1)) for f in frames)
s, log = play(msgs=[(1, {"cmd": "set", "top": {"brightness": 31}, "names": ["New"]}), (2, {"cmd": "get"})])
assert got(log)["brightness"] == 31 and got(log)["layers"][0]["name"] == "New" and frames[-1][1][4] == 0xFF
# the Mac slept: the port looks closed for a while, then the pad says ready again so the app can say hello again
class Nap(Console):
    connected = property(lambda s: not 1 < clock[0] < 2)
con.__class__ = Nap; log = play(msgs=[(.2, {"cmd": "hello"})])[1]; con.__class__ = Console; assert log.count("@@ready") == 2, log
assert play(TAP, (5, 3, 3.1), msgs=[(.5, {"cmd": "test", "on": True})])[0] == []
assert play((5, 3, 3.1), msgs=[(.5, {"cmd": "test", "on": True})], unplug=2)[0] == [0xCD]
s, log = play(TAP, msgs=[(.2, "{junk")] + whole({"layers": []}, .3))
assert s == [(CMD, 6)] and sum(l.startswith("@@error") for l in log) == 2
# app running: it opens things at once; after it quits, Spotlight again
hi = [(.5, {"cmd": "hello"})]
s, log = play((8, 1, 1.1), msgs=hi)
assert s == [] and '@@open {"type": "app", "name": "Brave Browser"}' in log
assert play((8, 3, 3.1), msgs=hi, unplug=2)[0] == [(CMD, SPACE), "Brave Browser", (ENTER,)]
# the pad confirms what is stored, and falls back to the backup
s, log = play(msgs=hi + [(1, {"cmd": "check"})])
assert f"@@crc {binascii.crc32(json.dumps(DEFAULT).encode())}" in log
pathlib.Path("config.bak").write_text(json.dumps(DEFAULT))
assert play(TAP, cfg="{")[0] == [(CMD, 6)]; os.remove("config.bak")
# the app checks in all the time: junk ahead of one hello only lasts until the next, and it doesn't keep the lights on
s, log = play((8, 3, 3.1), msgs=[(.5, '@@rea{"cmd": "hello"}'), (2, {"cmd": "hello"})]); assert s == [] and "@@hi 2" in log and any(l.startswith("@@open") for l in log)
play(cfg=with_(sleep_min=.05), msgs=[(t, {"cmd": "hello"}) for t in range(1, 8)]); assert frames[-1][0] < 3.2 and frames[-1][1][5:8] == b"\0\0\0"
# a damaged settings file still starts
s, log = play(TAP, cfg='{"layers": ['); assert s == [] and "@@ready" in log and log[0].startswith("@@error")
# lights
play(TAP, cfg=with_(effect="ripple")); assert len(frames) > 20 and frames[-1][0] < 3
for e in ("breathe", "wave", "rainbow", "twinkle"): play(cfg=with_(effect=e)); assert len(frames) > 100, e
play(cfg=with_(effect="off")); assert not any(any(frames[-1][1][4 + 4*i + 1:8 + 4*i]) for i in range(16))
play(cfg=with_(sleep_min=.05)); assert frames[-1][0] > 2.9 and frames[-1][1][5:8] == b"\0\0\0"
for r in range(4):
    c = with_(rotate=r)
    seen = [str(play((k, 1, 1.1), cfg=c)[0]) for k in range(16)]
    assert len(set(seen)) == 16, r
# music mode: keys only report presses, the lights put on a show, and nothing goes off late afterwards
import shows
tune = lambda t, on=True, show="shockwave": (t, {"cmd": "music", "on": on, "show": show, "colors": ["#0000FF"] * 16})
def lit(f, i): return tuple(f[1][4 + 4 * i + 1:8 + 4 * i])[::-1]  # colour of key i
s, log = play((0, 1, 1.5), (5, 2, 2.1), (8, 3, 3.1), (0, 5, 5.1), msgs=hi + [tune(.6), tune(4, False)])
assert s == [(CMD, 6)] and not any(l.startswith("@@open") for l in log), (s, log)      # only the press after it ended did anything
assert [l for l in log if "down" in l or "up" in l] == [f"@@{w} {k}" for k in (0, 5, 8, 0) for w in ("down", "up")]
for name in shows.SHOWS:
    play((9, 2, 2.4), (2, 3, 3.1), msgs=[tune(1, show=name)] + [(t, {"cmd": "beat"}) for t in (4, 4.5)] + [(5, {"cmd": "eq", "v": [255, 128, 40, 0]}), (6, {"cmd": "hit", "k": 7})])
    at = lambda t: [f for f in frames if f[0] <= t][-1]
    assert min(lit(at(2.028), 9)) > 120 and max(lit(at(2.3), 9)) > 200, (name, lit(at(2.028), 9), lit(at(2.3), 9))  # a white flash, then bright while held
    n = sum(2 <= t < 3 for t, _ in frames); assert (10 if name == "equalizer" else 25) <= n <= 42, (name, n)  # smooth; the equalizer rests when it is quiet
    assert len({f[1] for f in frames if 6 < f[0] < 6.3}) > 5, name                      # notes the app plays show as well
play(msgs=[tune(1, show="equalizer"), (2, {"cmd": "eq", "v": [255, 128, 0, 0]})]); f = [f for f in frames if f[0] < 2.1][-1]
assert lit(f, 12)[2] > 200 and lit(f, 0)[2] > 200 and lit(f, 13)[2] > 200 and lit(f, 1)[2] < 60 and lit(f, 15)[2] < 60
play((5, 2, 2.1), msgs=[tune(1, show="no such show")]); assert len(frames) > 20          # falls back to the first one
# the four corner keys together end it, and their release does nothing; the four middle ones ask for the next sound
corner = [(k, 2, 3.5) for k in (0, 3, 12, 15)]; mid = [(k, 2, 4) for k in (5, 6, 9, 10)]
s, log = play(*corner, (5, 5, 5.1), msgs=hi + [tune(1)]); assert s == [0xCD] and log.count("@@music off") == 1 and sum("@@up" in l for l in log) == 5, (s, log)
s, log = play(*mid, msgs=hi + [tune(1)]); assert s == [] and log.count("@@music next") == 1 and "@@music off" not in log
s, log = play(*corner[:3], msgs=hi + [tune(1)]); assert s == [] and "@@music off" not in log
s, log = play(*[(k, 2, 2.6) for k in (0, 3, 12, 15)], msgs=hi + [tune(1)]); assert "@@music off" not in log
# a half-done press when it starts: no late hold, tap or layer jump. The app going away ends it.
assert play((0, 1, 3), (5, 5, 5.1), msgs=[tune(1.2), tune(4, False)])[0] == [0xCD]
assert play((0, 1, 1.1), msgs=[tune(1.15)], cfg=dbl)[0] == []
s, log = play((0, 1, 3), (1, 5, 5.1), msgs=[tune(1.5), tune(4, False)], cfg=with_(hold={"type": "layer", "layer": 0, "momentary": True}, tap=none)); assert s == [(CMD, 25)], s
assert play((5, 4, 4.1), msgs=hi + [tune(1)], unplug=3)[0] == [0xCD]
s, log = play((0, 1, 1.1), cfg=with_({"type": "music"}, none), msgs=hi); assert '@@open {"type": "music"}' in log
s, log = play((0, 1, 1.1), (5, 3, 3.1), cfg=with_({"type": "music"}, none)); assert s == [0xCD] and any("app running" in l for l in log)
s, log = play((0, 3, 3.1), msgs=[(1, {"cmd": "music", "on": True, "show": "disco", "colors": ["#0000FF"]})]); assert s == [(CMD, 6)] and any(l.startswith("@@error") for l in log)
# on Windows the pad opens things through the Start menu and the Run box, with or without the web app
def win(tap): return with_(tap, none, system="windows")
RUN = (CMD, 0x15)
for msgs in ([], [(.2, {"cmd": "hello", "open": False})]):
    for tap, want in (({"type": "app", "name": "Notepad"}, [(CMD,), "Notepad", (ENTER,)]), ({"type": "url", "url": "example.com/a"}, [RUN, "https://example.com/a", (ENTER,)]),
                      ({"type": "url", "url": "http://localhost:3000"}, [RUN, "http://localhost:3000", (ENTER,)]), ({"type": "url", "url": "mailto:me@example.com"}, [RUN, "mailto:me@example.com", (ENTER,)]),
                      ({"type": "file", "path": "C:\\My files\\a.txt"}, [RUN, '"C:\\My files\\a.txt"', (ENTER,)]), ({"type": "keys", "codes": [0xE0, 6]}, [(0xE0, 6)])):
        s, log = play(TAP, cfg=win(tap), msgs=msgs); assert s == want and not any(l.startswith("@@open") for l in log), (s, want)
assert play((8, 1, 1.1), msgs=[(.2, {"cmd": "hello", "open": False})])[0] == [(CMD, SPACE), "Brave Browser", (ENTER,)]       # a Mac with the web app
s, log = play(TAP, cfg=win({"type": "music"}), msgs=[(.2, {"cmd": "hello", "open": False})]); assert s == [] and '@@open {"type": "music"}' in log   # the web app can do music mode
s, log = play(TAP, cfg=win({"type": "shortcut", "name": "x"})); assert s == [] and any("app running" in l for l in log)
WIN = json.loads((ROOT / "device/config-windows.json").read_text())
sent_by = [play((k, 1, 1.1), cfg=WIN)[0] for k in range(16)]; assert all(sent_by) and sent_by[0] == [(0xE0, 6)] and sent_by[9] == [(CMD,), "Microsoft Edge", (ENTER,)] and WIN["system"] == "windows", sent_by
s, log = play(TAP, msgs=[(.2, {"cmd": "set", "top": {"system": "windows"}}), (.4, {"cmd": "key", "l": 0, "k": 0, "v": {"color": "#000000", "tap": {"type": "app", "name": "Edge"}, "hold": none}})]); assert s == [(CMD,), "Edge", (ENTER,)]
# still exact after 60 days plugged in
START = 60 * 86400.0
assert play(HOLD)[0] == [(CMD, 27)] and play(TAP)[0] == [(CMD, 6)]
assert play((0, 1, 1.1), (0, 1.25, 1.35), cfg=dbl)[0] == ["2"]
play((9, 2, 2.4), msgs=[tune(1)]); assert len({f[1] for f in frames if 2 < f[0] < 2.6}) > 12
print("all checks passed")
