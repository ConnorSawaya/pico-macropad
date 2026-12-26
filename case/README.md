# The case

![The macro pad from the left: the USB cable, the glowing band along the side, and the foot that tilts it](../docs/side.jpg)

Four pieces that snap together: a base with a glowing white band, a top with a window for each key, a lid over the Pico, and a foot that tilts it 7 degrees. Lift the lid off to reach the Pico's BOOTSEL button, or pull the foot off to lay the case flat.

> **Fit:** checked on the computer against sizes measured from photos of the pad, not yet confirmed on a finished print. If something is tight or loose, the clearances are near the top of `model.py`.

## Files

| File | Use it for |
|---|---|
| `macropad_case.3mf` | Everything on one plate, for ElegooSlicer and a Centauri Carbon 2. About 2½ hours and 49 g. |
| `stl/` | The four pieces, already lying the right way to print. |
| `stl/two-color/` | The same pieces split into black and white bodies, for a printer that changes filament by itself. |
| `macropad_case.step` | Opening the case in CAD. |
| `model.py` | The design itself. |

## Printing

- **Filament:** black and white PLA, no supports.
- **Layers:** 0.2 mm for the first one, then 0.16 mm.
- **Colors:** print all four pieces together and change from black to white at 6.28 mm. That one change makes the glowing band. The white dots on the lid need a printer that changes filament by itself; otherwise they come out black.
- **Sticking to the bed:** use a brim of about 6 mm on the base and top, and a slow first layer. Without them, those two came loose in the first print.
- The lid and top print face down, so a smooth plate gives them a smooth face.

## Putting it together

![Exploded view: lid, top, pad, base and foot](../docs/exploded.jpg)

1. Drop the pad into the base.
2. Press the top on until it clicks.
3. Hook the front of the lid in, then press the back down.
4. Clip on the foot.

## Changing it

The case is drawn in Python with [build123d](https://github.com/gumyr/build123d). Change the numbers near the top of `model.py`, then:

```bash
pip install build123d
python model.py
```

It checks that the pad still fits and writes new STL and STEP files.
