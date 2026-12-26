# How the pad and the app talk

The pad shows up as a keyboard, a mouse, a small drive called CIRCUITPY and a serial port. The app uses the serial port and the drive. The [web app](../web) for Windows and Linux does the same from a browser, and you can write your own.

On a Mac the port is `/dev/cu.usbmodem…`. Its USB ID is `239A:80F4`, and the speed setting doesn't matter. Only one program can use it at a time, so quit the Macro Pad app first.

## Try it

This prints every key you press. It needs `pip install pyserial`.

```python
import sys
import serial

pad = serial.Serial(sys.argv[1], timeout=0.1)      # such as /dev/cu.usbmodem1101
pad.write(b'\n{"cmd": "hello"}\n')
while True:
    line = pad.readline().decode(errors="replace")
    if "@@" in line:
        print(line[line.index("@@") + 2:].strip())
```

## From the computer to the pad

One JSON object per line, up to 24,000 characters.

| Message | What it does | Answer |
|---|---|---|
| `{"cmd": "hello"}` | Says you're there. From then on, the pad asks you to open apps instead of typing their names, until you close the port. Add `"open": false` if you can't open things, as in a browser. The app repeats it every 3 seconds. | `hi 2` (2 is the version of the pad's program) |
| `{"cmd": "get"}` | Asks for the whole layout. | `cfg`, one `cfgl` per layer, `cfgend`, `layer` |
| `{"cmd": "key", "l": 0, "k": 3, "v": {…}}` | Changes key 3 on layer 0. | `ok` |
| `{"cmd": "set", "top": {…}, "names": ["Main"]}` | Changes settings outside the keys, and layer names. | `ok` |
| `{"cmd": "begin", "top": {…}}`, then `{"cmd": "part", "layer": {…}}` for each layer, then `{"cmd": "end"}` | Replaces the whole layout, in pieces that fit in the Pico's memory. | `ok` after `end` |
| `{"cmd": "layer", "layer": 1}` | Switches layer. | `layer` |
| `{"cmd": "test", "on": true}` | Reports key presses without running their actions. | `ok` |
| `{"cmd": "check"}` | Asks for a checksum of the stored settings. | `crc` |
| `{"cmd": "music", "on": true, "show": "vortex", "colors": ["#FF0000", …]}` | Starts music mode with a light show and 16 colors. `"on": false` ends it. | `ok` |
| `{"cmd": "beat"}` | Makes the light show pulse. | |
| `{"cmd": "eq", "v": [255, 128, 40, 0]}` | Sets the four bars of the Equalizer show, from 0 to 255. | |
| `{"cmd": "hit", "k": 5}` | Shows key 5 being played. | |

These change what the pad is doing right now, but don't store it. To store settings, write them to `config.json` on the drive, then send `check` and compare the answer with the CRC-32 of what you wrote. The app does the same, and keeps a spare copy in `config.bak`.

## From the pad to the computer

Every message is a line with `@@` in front. Other text can come before the `@@` on the same line, so look for the marker.

| Message | Meaning |
|---|---|
| `@@ready` | The pad has started, or has just noticed you. Say hello. |
| `@@down 3`, `@@up 3` | Key 3 was pressed or let go. |
| `@@open {…}` | A key wants you to open something. What follows is its action. |
| `@@layer 1` | The pad is now on layer 1. |
| `@@music off`, `@@music next` | In music mode, the four corner keys or the four middle keys were held. |
| `@@error …` | Something went wrong. The pad carries on. |

Keys count from 0 at the top left to 15 at the bottom right. Layers count from 0.

## A key

```json
{"name": "Copy", "color": "#003CFF", "tap": {"type": "keys", "codes": [227, 6]}, "hold": {"type": "none"}}
```

`double` is optional, for a double tap. An action's `type` decides what else it has:

| Type | Fields |
|---|---|
| `none` | |
| `keys` | `codes`: [USB keyboard codes](https://usb.org/sites/default/files/hut1_5.pdf) pressed together |
| `media` | `code`: a USB consumer control code, such as 205 for play and pause |
| `mouse` | `code`: 1 left, 2 right, 4 middle, 8 double click, 16 scroll up, 32 scroll down |
| `text` | `text`, and `enter` to press Return afterwards |
| `app`, `shortcut` | `name` |
| `url` | `url` |
| `file` | `path` |
| `layer` | `layer` (-1 for the next one), and `momentary` for only while held |
| `music` | `name`: which sound, if not the last one used |
| `wait` | `ms` |
| `macro` | `steps`: a list of actions |

A hold action can also have `"repeat": true`.

[`device/config.json`](../device/config.json) is a complete example, with all the settings outside the keys. One of them, `system`, is `mac` or `windows`: it decides whether the pad opens things through Spotlight, or through the Start menu and the Run box.
