"""The pad's side of shows.swift."""
import pathlib, sys
sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "device"))
import shows
colours = [(i * 16, 255 - i * 15, i * 53 % 256) for i in range(16)]
for name in ["shockwave", "lasers", "flood", "vortex", "equalizer", "aurora", "rain", "comet", "flip", "snake"]:
    s = shows.Show(name, colours); down = [False] * 16
    for n in range(240):
        now = 100_000 + n * 25
        if n == 4: s.press(9, now); down[9] = True
        if n == 14: down[9] = False
        if n == 20: s.press(2, now); down[2] = True
        if n == 60: down[2] = False
        if n > 80 and n % 7 == 0: s.press(n % 16, now)
        if n % 19 == 0: s.beat()
        s.levels = [n * (11 + k * 7) % 256 for k in range(4)]
        print(name, n, " ".join("%d,%d,%d" % c for c in s.frame(now, down)))
