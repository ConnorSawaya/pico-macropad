# Make your own sounds and light shows

You need the repo, a Mac with Xcode, and [Node](https://nodejs.org). Run `tests/test_music.sh` after a change: it checks that new sounds are in tune, start right away and never clip, and that the pad, the Mac app and the web app draw the same lights.

## A new sound

All sounds are in [`app/Sources/SoundKits.swift`](../app/Sources/SoundKits.swift). A `Kit` is one tile in the app's Sound list, with 16 sounds. Paste this next to the others:

```swift
    static let chime = Kit(id: "chime", name: "Chime", symbol: "wind", hues: (0.48, 0.60), labels: (0..<16).map { note(scale(major, 60, $0)) },
                           release: 0.8, reverb: 30) { n, s in
        let f = Synth.hz(Double(scale(major, 60, n)))
        var low = Osc(s.rate), high = Osc(s.rate)
        return s.mono(2.5) { t in (low.sine(f) + 0.4 * high.sine(f * 2.756) * fall(t, 6)) * rise(t, 0.002) * fall(t, 2) }
    }
```

Then add `chime` to the list called `all`, and it shows up in the Mac app.

The web app has its own copy of each sound, in [`web/sounds.js`](../web/sounds.js). Paste this next to the others there:

```js
  kit("chime", "Chime", "🎐", [0.48, 0.60], notes(major, 60), { release: 0.8, reverb: 30 }, (n, s) => {
    const f = hz(scale(major, 60, n)), low = osc(s), high = osc(s);
    return s.mono(2.5, t => (low.sine(f) + 0.4 * high.sine(f * 2.756) * fall(t, 6)) * rise(t, 0.002) * fall(t, 2));
  });
```

It also needs a line in `RIFFS` in [`web/music.js`](../web/music.js), with the notes to play as a preview:

```js
    "chime": [[0, 0, 0.5], [0.15, 5, 0.5], [0.3, 8, 0.8]],
```

The test checks that both apps make exactly the same sound.

| Part | What it does |
|---|---|
| `symbol` | The tile's icon: any [SF Symbols](https://developer.apple.com/sf-symbols/) name. |
| `hues` | The keys' colors, from the bottom left key to the top right one. 0 is red, 0.33 green, 0.67 blue. |
| `labels` | What each key says, bottom left first. |
| `release` | Seconds to fade after you let go. Leave it out for drums, which always play to the end. |
| `reverb`, `echo` | From 0 to about 55. |
| `n` | Which sound to make: 0 is the bottom left key, 15 the top right. |
| `scale(major, 60, n)` | Note `n` of a five-note scale starting at middle C (60). Notes from these scales never clash. There's `minor` too. |
| `rise(t, 0.002)` | Fades in over 0.002 seconds. |
| `fall(t, 2)` | Fades out. A bigger number is faster. |

`Osc` can make a `sine`, `saw`, `square` or `triangle`. `s.noise()` is hiss, and `Filter` makes things darker or brighter. Use `s.sound` in place of `s.mono` for separate left and right.

You don't need to worry about volume: every sound is evened out afterwards.

## A new light show

A show exists three times: in [`device/shows.py`](../device/shows.py) for the pad, in [`app/Sources/Shows.swift`](../app/Sources/Shows.swift) for the Mac app, and in [`web/shows.js`](../web/shows.js) for the web app. This one makes the whole pad glow brighter the more you play.

In `device/shows.py`, add `"glow"` to `SHOWS`, add `"glow": 200` to the numbers after `self.keep =`, and add this to the end of the file:

```python

    def glow(self, now):
        return 20 + (self.energy * 200 >> 8)
```

In `app/Sources/Shows.swift`, add `("glow", "Glow")` to `all`, add `"glow": 200` to `lasting`, and add this above `default:` in `draw`:

```swift
        case "glow":
            return 20 + of(energy, 200)
```

In `web/shows.js`, add `glow: 200` to `KEEP`, add `["glow", "Glow"]` to `LIST`, and add this above `flip()`:

```js
    glow() { return 20 + (this.energy * 200 >> 8); }
```

Last, add `"glow"` to the list of names in `tests/music/shows.swift`, `tests/music/shows.py` and `tests/web/shows.mjs`, so the test compares all three.

Good to know:

- A show returns how strongly the keys glow at rest, from 0 to 255. It can also light single keys: look at `shockwave` for an example.
- `energy` jumps up with every key press and dies away by itself. `waves` holds the latest presses.
- The number in `keep` and `lasting` is how much light is left after each frame, out of 256. Small numbers fade fast.
- Use whole numbers only. The Pico is much quicker with them.
- Swift works out `>>` before `*`, and Python and JavaScript after. In Swift, use `of(v, k)` for `v * k >> 8`.

To load a new show onto the pad, quit the Macro Pad app and run `./install.sh` (or `install.ps1` on Windows).
