"""16-key macro pad: Raspberry Pi Pico + Pimoroni Pico RGB Keypad Base.

Settings live in config.json, normally written by the Macro Pad app (a Mac app, or a web page for Windows and Linux).
The app also talks to this program over the USB serial console, one line at a time:
  app -> pad, JSON:
    hello {open} (every few seconds while the app runs; open false: it can't open things), get, check, test {on}, layer {layer}
    key {l, k, v}            one key's new settings
    set {top, names}         new settings outside the keys (lights, timing), layer names
    begin {top}, part {layer} for each layer, end     a whole new layout
    music {on, show, colors} music mode: keys only report presses, and the lights put on a show (shows.py)
    beat, eq {v}, hit {k}    for the show: the beat, how loud four bands are (0-255), a note the app played itself
  pad -> app, lines starting with @@ :
    ready, hi {version} (answers hello), down, up, layer, open, crc, ok, error
    music off (all four corner keys were held), music next (the four middle ones were)
    cfg (the settings outside the keys), cfgl (a layer) for each layer, cfgend

Whole layouts go in pieces, and the old one is dropped first: two big ones don't fit in the Pico's memory.
While the Mac app is running it opens apps, files and websites itself, which is instant.
Otherwise the pad types the name: into Spotlight on a Mac, into the Start menu or the Run box on Windows.
"""
import binascii
import gc
import json
import math
import time

import board
import busio
import digitalio
import shows
import supervisor
import usb_cdc
import usb_hid
from adafruit_hid.consumer_control import ConsumerControl
from adafruit_hid.keyboard import Keyboard
from adafruit_hid.keyboard_layout_us import KeyboardLayoutUS
from adafruit_hid.keycode import Keycode
from adafruit_hid.mouse import Mouse

supervisor.set_next_code_file("code.py", reload_on_error=True)  # start again if anything ever goes wrong

VERSION = 2  # goes up when an app needs something new from this program
BUTTONS_ADDR = 0x20  # TCA9555 I/O expander, buttons are active low
# Times are whole milliseconds: CircuitPython's float clock moves in 30 ms steps after a day and 250 ms after a week.
REPEAT_MS = 120
FADE_MS = 600
RIPPLE_MS = 1200
DOUBLE_MS = 280  # time allowed between the two taps of a double tap
CORNERS, MIDDLE, GESTURE_MS = (0, 3, 12, 15), (5, 6, 9, 10), 800  # held together in music mode: leave, next sound
NOTHING = {"type": "none"}
MAX_LINE = 24_000
EMPTY_KEY = {"name": "", "color": "#200000", "tap": {"type": "none"}, "hold": {"type": "none"}}

i2c = busio.I2C(board.GP5, board.GP4, frequency=400_000)
while not i2c.try_lock():
    pass
spi = busio.SPI(board.GP18, board.GP19)
while not spi.try_lock():
    pass
spi.configure(baudrate=4_000_000)
cs = digitalio.DigitalInOut(board.GP17)
cs.switch_to_output(True)

keyboard = Keyboard(usb_hid.devices)
layout = KeyboardLayoutUS(keyboard)
consumer = ConsumerControl(usb_hid.devices)
mouse = Mouse(usb_hid.devices)
console = usb_cdc.console


def clock():
    return time.monotonic_ns() // 1_000_000


def say(word, *rest):
    print("@@" + word, *rest)


def rgb(text):
    n = int(text[1:], 16)
    return (n >> 16 & 255, n >> 8 & 255, n & 255)


def check_key(k):
    """Raise unless this is a whole key: a half-made one must not stop the main loop later."""
    for part in (k["tap"], k["hold"], k.get("double") or NOTHING):
        if not isinstance(part["type"], str):
            raise ValueError("a key has no action type")
    return rgb(k["color"])


class Pad:
    """The active settings, checked and unpacked so the main loop stays fast."""

    def __init__(self, cfg):
        self.layers, self.colours = [], []
        for l in cfg["layers"]:
            if len(l["keys"]) != 16:
                raise ValueError("every layer needs 16 keys")
            self.colours.append([check_key(k) for k in l["keys"]])
            self.layers.append(l["keys"])
        if not self.layers:
            raise ValueError("there are no layers")
        self.top(cfg)

    def top(self, cfg):
        """Everything outside the keys."""
        new = {
            "pressed": rgb(cfg.get("pressed", "#FFFFFF")),
            "brightness": max(0, min(31, int(cfg.get("brightness", 6)))),
            "effect": cfg.get("effect", "static"),
            "speed": max(1, min(10, cfg.get("speed", 4))),
            "fade": bool(cfg.get("fade", True)),
            "natural": bool(cfg.get("natural", False)),
            "sleep": int(cfg.get("sleep_min", 0) * 60_000),
            "hold": int(cfg.get("hold_ms", 400)),
            "spotlight": cfg.get("spotlight_ms", 700) / 1000,
            "windows": cfg.get("system") == "windows",
            "wiring": [rotated(i, cfg.get("rotate", 0)) for i in range(16)],
        }
        for name, value in new.items():
            setattr(self, name, value)


def rotated(i, turns):
    """Map a key's place in the layout to its place on the board."""
    row, col = divmod(i, 4)
    for _ in range(turns % 4):
        row, col = 3 - col, row
    return row * 4 + col


def load():
    for name in ("config.json", "config.bak"):  # the backup covers an interrupted save
        try:
            gc.collect()
            with open(name) as f:
                cfg = json.load(f)
            return cfg, Pad(cfg)
        except (OSError, ValueError, KeyError, TypeError, AttributeError, MemoryError) as e:
            cfg = None
            say("error", name + ":", repr(e))
    cfg = {"layers": [{"name": "Empty", "keys": [EMPTY_KEY] * 16}]}
    return cfg, Pad(cfg)


def stored_crc():
    """Checksum of the settings file as the pad itself sees it."""
    crc = 0
    with open("config.json", "rb") as f:
        while True:
            part = f.read(512)
            if not part:
                return crc
            crc = binascii.crc32(part, crc)


def set_host(on):
    """While the app is connected, saving must not restart the pad."""
    global host
    host = on
    supervisor.runtime.autoreload = not on


def read_buttons():
    buf = bytearray(2)
    try:
        i2c.writeto_then_readfrom(BUTTONS_ADDR, b"\x00", buf)
    except OSError:
        return was  # a glitch on the wires: try again next time round
    raw = ~(buf[0] | buf[1] << 8) & 0xFFFF
    return [bool(raw >> w & 1) for w in pad.wiring]


def show(colours):
    """APA102 frame: 4 zero bytes, (brightness, B, G, R) per light, 4 end bytes."""
    frame = bytearray(4 + 16 * 4 + 4)
    for i, (r, g, b) in enumerate(colours):
        at = 4 + pad.wiring[i] * 4
        frame[at:at + 4] = bytes((0xE0 | pad.brightness, b, g, r))
    cs.value = False
    spi.write(frame)
    cs.value = True


def wheel(h):
    """Hue 0-1 to a full-strength colour."""
    h = h % 1 * 3
    f = int((h % 1) * 255)
    return ((255 - f, f, 0), (0, 255 - f, f), (f, 0, 255 - f))[int(h) % 3]


def scale(c, k):
    return (int(c[0] * k), int(c[1] * k), int(c[2] * k))


def mix(a, b, k):
    return tuple(int(x + (y - x) * k) for x, y in zip(a, b))


def lights(now):
    base = pad.colours[layer]
    t = now % 1_000_000 / 1000 * pad.speed
    if pad.effect == "off":
        out = [(0, 0, 0)] * 16
    elif pad.effect == "breathe":
        k = 0.55 + 0.45 * math.sin(t * 0.8)
        out = [scale(c, k) for c in base]
    elif pad.effect == "wave":
        out = [scale(c, 0.55 + 0.45 * math.sin(t - (i % 4 + i // 4) * 0.8)) for i, c in enumerate(base)]
    elif pad.effect == "rainbow":
        out = [wheel(t * 0.05 + (i % 4 + i // 4) / 8) for i in range(16)]
    elif pad.effect == "twinkle":
        out = [scale(c, 0.55 + 0.45 * math.sin(t * (0.5 + i * 7 % 16 / 16) + i * 2.4)) for i, c in enumerate(base)]
    elif pad.effect == "ripple":
        out = [scale(c, 0.4) for c in base]
        for p in range(16):
            age = now - pressed_at[p]
            if age < RIPPLE_MS:
                front = age / 1000 * (2 + pad.speed)
                for i in range(16):
                    gap = abs(math.sqrt((i % 4 - p % 4) ** 2 + (i // 4 - p // 4) ** 2) - front)
                    if gap < 1:
                        out[i] = mix(out[i], pad.pressed, (1 - gap) * (1 - age / RIPPLE_MS))
    else:
        out = list(base)
    for i in range(16):
        if was[i]:
            out[i] = pad.pressed
        elif pad.fade and now - released[i] < FADE_MS:
            out[i] = mix(pad.pressed, out[i], (now - released[i]) / FADE_MS)
    return out


def set_layer(n):
    global layer
    layer = n % len(pad.layers)
    say("layer", layer)


def type_open(kind, text):
    """Open something by typing its name where the computer looks for things."""
    if not pad.windows:
        keyboard.send(Keycode.COMMAND, Keycode.SPACE)  # Spotlight
    elif kind == "app":
        keyboard.send(Keycode.GUI)  # the Start menu
    else:
        keyboard.send(Keycode.GUI, Keycode.R)  # the Run box: it wants whole addresses, and quotes round spaces
        if kind == "file":
            text = '"' + text + '"'
        elif "://" not in text and not text.startswith("mailto:"):
            text = "https://" + text
    time.sleep(pad.spotlight)
    layout.write(text)
    time.sleep(pad.spotlight)
    keyboard.send(Keycode.ENTER)


def run(action):
    kind = action["type"]
    if kind == "keys":
        keyboard.send(*action["codes"])
    elif kind == "media":
        consumer.send(action["code"])
    elif kind == "text":
        layout.write(action["text"])
        if action.get("enter"):
            keyboard.send(Keycode.ENTER)
    elif kind == "mouse":
        code = action["code"]
        if code in (16, 32):  # scroll up, down
            mouse.move(wheel=3 if (code == 16) != pad.natural else -3)  # natural scrolling turns the wheel round
        elif code == 8:
            mouse.click(1)
            time.sleep(0.05)
            mouse.click(1)
        else:  # 1 left, 2 right, 4 middle
            mouse.click(code)
    elif kind in ("app", "url", "file", "shortcut", "music"):
        if host and (opens or kind == "music"):
            say("open", json.dumps(action))
        elif kind in ("shortcut", "music") or kind == "file" and not pad.windows:
            raise ValueError("this key needs the Macro Pad app running")
        else:
            type_open(kind, action[{"app": "name", "url": "url", "file": "path"}[kind]])
    elif kind == "layer":
        n = action.get("layer", -1)
        set_layer(layer + 1 if n < 0 else n)
    elif kind == "wait":
        time.sleep(min(action.get("ms", 100), 10_000) / 1000)
    elif kind == "macro":
        jobs.append([action["steps"], 0, 0])


def attempt(action):
    """Run an action; a bad one is reported instead of stopping the pad. Says whether it worked."""
    global stuck
    if testing:
        return True
    try:
        run(action)
        return True
    except Exception as e:  # nothing a key does may stop the pad: OSError is a sleeping or unplugged Mac
        stuck = True
        say("error", repr(e))
        return False


def advance():
    """Run the macro steps that are due. A pause never blocks: other keys and the app keep working."""
    while jobs:
        job = jobs[0]
        if clock() < job[2]:
            return
        if job[1] >= len(job[0]):
            jobs.pop(0)
            continue
        step = job[0][job[1]]
        job[1] += 1
        if step.get("type") == "wait":
            job[2] = clock() + min(step.get("ms", 100), 10_000)
        elif not attempt(step):
            jobs.pop(0)  # don't carry on with half a macro


def command(line):
    """Handle one line from the Mac app."""
    global cfg, pad, testing, layer, arriving, opens
    try:
        msg = json.loads(line.decode())
        line = None
        cmd = msg["cmd"]
        if cmd == "hello":
            if not host:
                set_host(True)
            opens = bool(msg.get("open", True))
            say("hi", VERSION)
        elif cmd == "check":
            say("crc", stored_crc())
        elif cmd == "get":
            say("cfg", json.dumps({k: v for k, v in cfg.items() if k != "layers"}))
            for l in cfg["layers"]:
                say("cfgl", json.dumps(l))
            say("cfgend")
            say("layer", layer)
        elif cmd == "key":
            colour = check_key(msg["v"])
            pad.layers[msg["l"]][msg["k"]] = msg["v"]  # the same lists cfg holds
            pad.colours[msg["l"]][msg["k"]] = colour
            say("ok")
        elif cmd == "set":
            new = dict(cfg)
            new.update(msg["top"])
            pad.top(new)
            cfg.update(msg["top"])
            for l, name in zip(cfg["layers"], msg.get("names", ())):
                l["name"] = name
            say("ok")
        elif cmd == "begin":
            arriving = layer
            cfg = dict(msg["top"])
            cfg["layers"] = []
            pad.colours, pad.layers, layer = [pad.colours[layer]], [[EMPTY_KEY] * 16], 0
            gc.collect()
        elif cmd == "part":
            if arriving is not None:
                cfg["layers"].append(msg["layer"])
                gc.collect()
        elif cmd == "end":
            if arriving is not None:
                pad = Pad(cfg)
                layer, arriving = min(arriving, len(pad.layers) - 1), None
                say("ok")
        elif cmd == "layer":
            set_layer(int(msg["layer"]))
        elif cmd == "test":
            testing = bool(msg["on"])
            say("ok")
        elif cmd == "music":
            if msg["on"]:
                start_music(msg["show"], [rgb(c) for c in msg["colors"]])
            else:
                stop_music()
            say("ok")
        elif music and cmd == "beat":
            music.beat()
        elif music and cmd == "eq":
            music.levels = [int(v) for v in msg["v"][:4]]
        elif music and cmd == "hit":
            music.press(int(msg["k"]) & 15, clock())
        return cmd
    except Exception as e:
        say("error", repr(e))
        go_back()


def start_music(show, colours):
    """From now on keys only report presses, and the lights put on a show."""
    global music
    if len(colours) != 16:
        raise ValueError("a show needs 16 colours")
    if music:
        music.set(show, colours)
    else:
        settle()
        music = shows.Show(show, colours)


def stop_music():
    global music
    if music:
        settle()
        music = None


def settle():
    """Forget presses that are half way, so nothing goes off late when music mode starts or stops."""
    global visits
    if visits:
        visits = []
        set_layer(home)
    for i in range(16):
        active[i] = next_hold[i] = single_due[i] = None


def go_back():
    """A new layout didn't make it across: use the stored one again."""
    global cfg, pad, layer, arriving
    if arriving is not None:
        arriving = cfg = None
        cfg, pad = load()
        layer = 0


def serve():
    """Listen to the Mac app, and notice when it comes and goes."""
    global inbox, linked, testing, last_use
    on = bool(console and console.connected)
    if on != linked:
        linked = on
        if on:
            say("ready")  # the app answers with hello. It also comes back this way after the Mac has slept.
        else:
            testing = False
            stop_music()
            set_host(False)
            inbox = bytearray()
            go_back()
    try:
        while on and console.in_waiting:
            inbox += console.read(min(console.in_waiting, 256))
            if b"\n" in inbox:
                *lines, rest = bytes(inbox).split(b"\n")
                inbox = bytearray(rest)
                for line in lines:
                    if line.strip() and command(line) != "hello":  # the app checking in doesn't keep the lights on
                        last_use = clock()
            elif len(inbox) > MAX_LINE:
                raise MemoryError("message too long")
    except MemoryError as e:
        inbox = bytearray()
        gc.collect()
        say("error", repr(e))
        go_back()


cfg, pad = load()
layer = 0
host = False             # the app is connected
opens = True             # and will open things for us, which a web page can't
testing = False          # app's test mode: report presses, run nothing
was = [False] * 16
released = [-10_000] * 16
pressed_at = [-10_000] * 16
single_due = [None] * 16  # when a tap counts as single, for keys with a double tap
active = [None] * 16     # key settings latched at press, so layer changes are safe
next_hold = [None] * 16  # when the hold action is next due
held = [False] * 16      # hold action already ran for this press
visits = []              # "only while held" layers now held: (key, layer it switched to)
home = 0                 # layer to return to when the last of them is let go
jobs = []                # macros under way: [steps, next step, when it may run]
stuck = False            # an action failed half way: let go of all keys as soon as the Mac listens
inbox = bytearray()
linked = False           # the serial port is open at the Mac's end
arriving = None          # a new layout is on its way; the layer to show after it
music = None             # the light show, while music mode is on
gesture = None           # the four keys held together in music mode, and since when
gesture_at = frame_due = 0
last_use = clock()
last_frame = None


def press(i, action):
    global home
    before = layer
    attempt(action)
    if action.get("momentary") and action["type"] == "layer" and not testing:
        if not visits:
            home = before
        visits.append((i, layer))


def leave(i):
    """Key i let go: drop its layer visit, if it had one."""
    global visits
    left = [v for v in visits if v[0] != i]
    if len(left) != len(visits):
        visits = left
        set_layer(left[-1][1] if left else home)


def tap(i):
    """The tap of a key that waited to see if it was a hold or a double tap. By now it has been let go."""
    single_due[i] = None
    action = active[i]["tap"]
    if not (action["type"] == "layer" and action.get("momentary")):
        attempt(action)


def play(down, now):
    """One turn of music mode: tell the app about presses first, then move the lights on."""
    global gesture, gesture_at, frame_due, frame
    for i in range(16):
        if down[i] and not was[i]:
            say("down", i)
            music.press(i, now)
        elif was[i] and not down[i]:
            say("up", i)
    if now >= frame_due:
        frame_due = now + shows.FRAME_MS
        frame = music.frame(now, down)
    four = CORNERS if all([down[i] for i in CORNERS]) else MIDDLE if all([down[i] for i in MIDDLE]) else None
    if four != gesture:
        gesture, gesture_at = four, now
    elif four and gesture_at is not None and now - gesture_at > GESTURE_MS:
        gesture_at = None  # once each time
        if four == CORNERS:
            stop_music()
            say("music", "off")
        else:
            say("music", "next")


frame = [(0, 0, 0)] * 16
while True:
    serve()
    advance()
    if stuck:
        try:
            keyboard.release_all()
            stuck = False
        except Exception:
            pass

    down = read_buttons()
    now = clock()
    if music:
        play(down, now)
    for i in () if music or gesture else range(16):
        if down[i] and not was[i]:
            say("down", i)
            for j in range(16):  # taps still waiting for a second one come before this key
                if j != i and single_due[j] is not None:
                    tap(j)
            key = active[i] = pad.layers[layer][i]
            pressed_at[i] = now
            held[i] = False
            next_hold[i] = None
            has_hold = key["hold"]["type"] != "none"
            double = key.get("double") or NOTHING
            if single_due[i] is not None:  # second tap in time
                single_due[i] = None
                held[i] = True
                press(i, double)
            elif not has_hold and double["type"] == "none":
                held[i] = True
                press(i, key["tap"])  # nothing to wait for, so fire at once
            elif has_hold:
                next_hold[i] = now + pad.hold
        elif down[i] and next_hold[i] is not None and now >= next_hold[i]:
            hold = active[i]["hold"]
            press(i, hold)
            held[i] = True
            next_hold[i] = now + REPEAT_MS if hold.get("repeat") else None
        elif was[i] and not down[i]:
            say("up", i)
            released[i] = now
            if active[i] and not held[i]:
                if (active[i].get("double") or NOTHING)["type"] != "none":
                    single_due[i] = now + DOUBLE_MS
                else:
                    tap(i)
            leave(i)
            next_hold[i] = None
        elif single_due[i] is not None and now >= single_due[i]:
            tap(i)
    if any(down):
        last_use = now
    was_down, was = was, down

    if gesture and not music:  # music mode just ended: its last keys do nothing until all are up again
        for i in range(16):
            if was_down[i] and not down[i]:
                say("up", i)
        if not any(down):
            gesture = None
    if pad.sleep and now - last_use > pad.sleep:
        frame = [(0, 0, 0)] * 16
    elif not music:
        frame = lights(now)
    frame_id = (frame, pad.brightness, pad.wiring)
    if frame_id != last_frame:
        show(frame)
        last_frame = frame_id
    time.sleep(0.001 if music else 0.01)
