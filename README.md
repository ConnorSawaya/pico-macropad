<p align="center"><img src="docs/icon.png" width="112" alt="App icon: a small 3D macro pad with glowing keys"></p>
<h1 align="center">Pico Macro Pad</h1>
<p align="center">A 16-key light-up macro pad: a Raspberry Pi Pico, a Mac app to set it up, and a 3D-printed case that glows.</p>
<p align="center"><a href="https://github.com/ConnorSawaya/pico-macropad/actions/workflows/tests.yml"><img src="https://github.com/ConnorSawaya/pico-macropad/actions/workflows/tests.yml/badge.svg?branch=main" alt="Tests"></a></p>

![The macro pad in its black case, with blue, purple, green and orange keys and a band of the same light running round the case](docs/hero.jpg)
<p align="center"><sub>3D render of the pad in its case</sub></p>

## What it does

- **Three actions on every key.** Tap, double tap and hold can each press a shortcut, type text, control media, click the mouse, open an app, website or file, run an Apple Shortcut, or play a macro.
- **Opens things instantly.** While the app runs, even with its window closed, it opens apps for the pad right away. Without the app, the pad types the name into Spotlight instead.
- **Layers.** Up to 6 sets of 16 keys.
- **Lights.** A color for every key, 8 themes and 6 effects.
- **Music mode.** The keys become an instrument with 20 sounds, 11 beats and 12 light shows.
- **Remembers everything itself.** Settings are stored on the pad, so your shortcuts work on any Mac you plug it into.

## The Mac app

Click a key, pick what it does, and the real pad changes right away. Press a key on the pad and it lights up on screen.

![The app's Key tab: the 16 keys on the left, and the color and action of the selected key on the right](docs/app-keys.png)

![The app's Lights tab: effects, brightness, speed and color themes](docs/app-lights.png)

## Music mode

![The app's Music tab: every key shows its note, next to a grid of 20 sounds](docs/app-music.png)

The Mac makes the sound and the pad makes the light. All 20 sounds are synthesized by the app, with no recordings: Neon, Chords, Keys, Organ, Bells, Marimba, Harp, Steel Drum, Flute, Choir, Strings, Space, Guitar, Acid, 808, Club, Taiko, Lo-Fi, Arcade and Sci-Fi.

Turn on a beat to play along with, or the arpeggio to have held keys play one after another in time.

![The app playing the Taiko drums with the Comet light show and the Funk beat](docs/app-beats.png)

On the pad, hold these for about a second:

- **All 4 corner keys** to go back to your shortcuts
- **The 4 middle keys** for the next sound

![The twelve light shows, animated: Shockwave, Fireworks, Lasers, Flood, Vortex, Disco, Equalizer, Aurora, Rain, Comet, Flip and Snake](docs/light-shows.webp)
<p align="center"><sub>The twelve light shows, drawn by the same code that runs on the pad</sub></p>

## The case

Four printed pieces that snap together, with no screws, glue or supports. A thin white band around the middle picks up the light from the keys.

![Exploded render: the lid, the top with its key windows, the pad, the base with its white band, and the foot](docs/exploded.jpg)

Print files, settings and assembly steps are in [`case/`](case).

## Build your own

You need:

- A Raspberry Pi Pico with its pins soldered on (a Pico H comes that way). A Pico W won't work without changes.
- A [Pimoroni Pico RGB Keypad Base](https://shop.pimoroni.com/products/pico-rgb-keypad-base)
- A micro-USB cable that carries data
- For the case: about 50 g of PLA, black and white

### 1. Load the pad

```bash
git clone https://github.com/ConnorSawaya/pico-macropad.git
cd pico-macropad
```

Hold the Pico's **BOOTSEL** button while you plug it in, then run:

```bash
./install.sh
```

This downloads CircuitPython and Adafruit's keyboard library, and replaces whatever was on the Pico. The pad then works right away with a starter layout. If the copy gets stuck, unplug the Pico and run it again.

### 2. Build the app

You need an Apple silicon Mac with macOS 15 or later, and Xcode 26 or later.

```bash
app/build.sh install
```

This puts **Macro Pad** in your Applications folder and opens it. If macOS asks to let it use a removable drive, click **Allow**: that drive is the pad, and it's where your settings are saved.

### 3. Print the case

See [`case/`](case).

## Make it yours

- [Make your own sounds and light shows](docs/make-your-own.md), with an example of each
- [How the pad and the app talk](docs/usb.md), for writing your own app
- [The keypad's pins and sizes](docs/hardware.md), for your own firmware or case

## How it works

| Folder | What's inside |
|---|---|
| [`device/`](device) | The pad's program, in CircuitPython. `code.py` runs the keys and lights, `shows.py` the music mode light shows. |
| [`app/`](app) | The Mac app, in SwiftUI. |
| [`case/`](case) | The case: print files, a STEP file and the Python code that draws it. |
| [`tests/`](tests) | Checks that run without a pad or a speaker. |

The app and the pad talk over USB in [short lines of JSON](docs/usb.md). When you change something, the app sends just that change, saves the settings to the pad's drive, and shows "Saved to pad" only once the pad confirms its copy matches.

To run the tests:

```bash
vendor/get.sh && python3 tests/test_macropad.py && tests/test_music.sh
```

## Good to know

- The pad types like a US keyboard, so it can't type accents or emoji.
- Opening files, running Apple Shortcuts and Music mode need the Mac app to be running.
- Text on a key is stored unprotected on the pad. Don't put passwords there.

## Credits

Built on [CircuitPython](https://circuitpython.org) and [Adafruit's HID library](https://github.com/adafruit/Adafruit_CircuitPython_HID). The keypad is made by [Pimoroni](https://shop.pimoroni.com). This project isn't connected to any of them.

## License

[MIT](LICENSE). Use, change and share the code and the case however you like, as long as you keep the copyright notice. CircuitPython and Adafruit's library are downloaded separately and come with their own licenses.
