"""Music mode's light shows: the Mac plays the sounds, this makes the pad's lights dance.

Whole numbers only: on this chip they are quicker than fractions and leave nothing behind to tidy up.
The app draws the same shows on screen (app/Sources/Shows.swift), so change both together.
"""
import math
import random

FRAME_MS = 25
SHOWS = ("shockwave", "fireworks", "lasers", "flood", "vortex", "disco", "equalizer", "aurora",
         "rain", "comet", "flip", "snake")
RING = (0, 1, 2, 3, 7, 11, 15, 14, 13, 12, 8, 4)  # keys round the outside
CORE = (5, 6, 10, 9)                              # and round the middle
PATH = (0, 1, 2, 3, 7, 6, 5, 9, 10, 11, 15, 14, 13, 12, 8, 4)  # a loop through every key
VIVID = ((255, 0, 30), (255, 70, 0), (255, 170, 0), (120, 255, 0), (0, 255, 50), (0, 255, 190),
         (0, 140, 255), (30, 30, 255), (130, 0, 255), (255, 0, 200))
# How far apart two keys are, 32 to a key, and one turn of a sine wave in 64 steps
NEAR = [bytes([int(32 * math.sqrt((p % 4 - i % 4) ** 2 + (p // 4 - i // 4) ** 2)) for i in range(16)]) for p in range(16)]
WAVE = bytes([int(127.5 + 127.5 * math.sin(n * math.pi / 32)) for n in range(64)])


class Show:
    def __init__(self, name, colours):
        self.r, self.g, self.b = [0] * 16, [0] * 16, [0] * 16  # each key's light, fading away
        self.bars, self.tops, self.levels = [0] * 4, [0] * 4, [0] * 4
        self.pulse = self.spin = self.energy = self.changed = 0
        self.set(name, colours)

    def set(self, name, colours):
        self.name = name if name in SHOWS else SHOWS[0]
        self.draw = getattr(self, self.name)
        self.colours = colours
        self.rest = list(colours)  # what each key glows with when nothing is happening
        self.waves, self.pops = [], []
        # how much light is left after each frame, out of 256
        self.keep = {"shockwave": 172, "fireworks": 222, "lasers": 190, "flood": 247, "vortex": 140, "disco": 256, "equalizer": 200, "rain": 205, "comet": 205, "flip": 256, "snake": 150, "aurora": 240}[self.name]

    def press(self, i, now):
        self.r[i] = self.g[i] = self.b[i] = 255
        self.energy = min(255, self.energy + 90)
        name = self.name
        if name == "fireworks":
            spots = sorted((NEAR[i][k] + random.randint(0, 40), k) for k in range(16) if k != i)[:11]
            for n, (_, k) in enumerate(spots):
                self.pops.append((now + 50 + n * 42 + random.randint(0, 30), k, (255, 255, 255) if n % 4 == 3 else random.choice(VIVID)))
            self.pops = sorted(self.pops)[-50:]
        elif name == "disco":
            self.shuffle(16)
        elif name == "flip":
            self.spin += 1
        elif name == "lasers":
            line = []
            for k in range(16):
                x, y = abs(k % 4 - i % 4), abs(k // 4 - i // 4)
                if k != i and ((x == y) if self.spin & 1 else (x == 0 or y == 0)):  # straight beams, then diagonal ones
                    line.append((max(x, y) * 45, k))
            self.spin += 1
            self.waves.append([i, now, self.colours[i], line])
        elif name in ("comet", "rain", "shockwave", "flood", "aurora"):
            self.waves.append([i, now, self.colours[i], 1 << i])
            if name == "flood":
                self.rest[i] = self.colours[i]
        if len(self.waves) > 8:
            self.waves.pop(0)

    def beat(self):
        self.pulse = 255
        if self.name in ("vortex", "snake"):
            self.energy = min(255, self.energy + 45)
        elif self.name == "disco":
            self.shuffle(8)
        elif self.name == "flip":
            self.spin += 1

    def shuffle(self, n):
        for _ in range(n):
            self.rest[random.randint(0, 15)] = random.choice(VIVID)

    def frame(self, now, down):
        """The 16 colours to show now."""
        r, g, b, keep = self.r, self.g, self.b, self.keep
        if keep < 256:
            for i in range(16):
                r[i] = r[i] * keep >> 8
                g[i] = g[i] * keep >> 8
                b[i] = b[i] * keep >> 8
        self.pulse = self.pulse * 220 >> 8
        self.energy = self.energy * 250 >> 8
        self.down = down
        glow = self.draw(now) + (self.pulse >> 2)
        out = []
        for i in range(16):
            x, y, z = self.rest[i]
            k = 200 if down[i] else glow
            x = r[i] + (x * k >> 8)
            y = g[i] + (y * k >> 8)
            z = b[i] + (z * k >> 8)
            if down[i]:  # held keys stay bright, towards white
                x, y, z = x + 60, y + 60, z + 60
            out.append((x if x < 255 else 255, y if y < 255 else 255, z if z < 255 else 255))
        return out

    # Each show adds its light, drops what has finished, and says how strongly the keys glow at rest.

    def shockwave(self, now, slow=2, life=700, rest=16):
        r, g, b = self.r, self.g, self.b
        for p, start, (cr, cg, cb), _ in self.waves:
            age = now - start
            front, power, near = age >> slow, 255 - age * 255 // life, NEAR[p]
            if power > 0:
                for i in range(16):
                    gap = near[i] - front
                    if gap < 0:
                        gap = -gap
                    if gap < 32:
                        k = (32 - gap) * power >> 5
                        if cr * k >> 8 > r[i]:
                            r[i] = cr * k >> 8
                        if cg * k >> 8 > g[i]:
                            g[i] = cg * k >> 8
                        if cb * k >> 8 > b[i]:
                            b[i] = cb * k >> 8
        if self.waves and now - self.waves[0][1] > life:
            self.waves.pop(0)
        return rest

    def fireworks(self, now):
        while self.pops and self.pops[0][0] <= now:
            _, i, c = self.pops.pop(0)
            self.r[i], self.g[i], self.b[i] = c
        return 8

    def lasers(self, now):
        for w in self.waves:
            age, (cr, cg, cb) = now - w[1], w[2]
            if age < 240 or self.down[w[0]]:  # a held key keeps its beams on, flickering
                k = 256 if age < 240 else 130 + (WAVE[now // 9 & 63] >> 2)
                for at, i in w[3]:
                    if at <= age:
                        self.r[i], self.g[i], self.b[i] = cr * k >> 8, cg * k >> 8, cb * k >> 8
            else:
                w[1] = -10_000
        if self.waves and self.waves[0][1] < 0:
            self.waves.pop(0)
        return 10

    def flood(self, now):
        for w in self.waves:
            front, near, c = (now - w[1]) * 9 >> 5, NEAR[w[0]], w[2]
            for i in range(16):
                if not w[3] >> i & 1 and near[i] <= front:  # the paint has just arrived here
                    w[3] |= 1 << i
                    self.r[i], self.g[i], self.b[i] = c
                    self.rest[i] = c
        if self.waves and self.waves[0][3] == 0xFFFF:
            self.waves.pop(0)
        return 26

    def vortex(self, now):
        r, g, b, e, c = self.r, self.g, self.b, self.energy, self.colours
        self.spin = spin = (self.spin + 5 + (e >> 3)) & 1023  # 1024 to a turn
        power = 80 + (e * 175 >> 8)
        for keys, turn, step, arms in ((RING, spin, 85, (c[12], c[3])), (CORE, 1023 - spin, 256, (c[6], c[9]))):
            for n in range(len(keys)):
                at = n * step + turn & 1023
                k = 255 - (at >> 1 & 255)  # two arms, each with a tail
                k = ((k * k >> 8) * k >> 8) * power >> 8
                i, (cr, cg, cb) = keys[-n], arms[at >> 9]
                r[i], g[i], b[i] = max(r[i], cr * k >> 8), max(g[i], cg * k >> 8), max(b[i], cb * k >> 8)
        return 6

    def disco(self, now):
        if now - self.changed > 700:
            self.changed = now
            self.shuffle(4)
        r, g, b, power = self.r, self.g, self.b, 90 + (self.energy * 165 >> 8)
        for i in range(16):
            cr, cg, cb = self.rest[i]
            r[i] += ((cr * power >> 8) - r[i]) * 80 >> 8
            g[i] += ((cg * power >> 8) - g[i]) * 80 >> 8
            b[i] += ((cb * power >> 8) - b[i]) * 80 >> 8
        return 0

    def equalizer(self, now):
        r, g, b = self.r, self.g, self.b
        for col in range(4):
            v = max(self.levels[col], self.bars[col] - 12)
            self.bars[col] = v
            top = self.tops[col] = max(v, self.tops[col] - 4)
            for row in range(4):  # 0 is the bottom
                k = (v - row * 64) * 4
                i = 12 - row * 4 + col
                if k > 0:
                    k = 255 if k > 255 else k
                    cr, cg, cb = self.colours[i]
                    r[i], g[i], b[i] = max(r[i], cr * k >> 8), max(g[i], cg * k >> 8), max(b[i], cb * k >> 8)
            if top > 20:  # a white dot floats on top and sinks slowly
                i = 12 - (min(top, 255) >> 6) * 4 + col
                r[i], g[i], b[i] = max(r[i], 120), max(g[i], 120), max(b[i], 120)
        return 6

    def aurora(self, now):
        self.shockwave(now, 3, 1400)
        (ar, ag, ab), (br, bg, bb) = self.colours[12], self.colours[3]
        t, rest = now >> 5, self.rest
        for i in range(16):
            x, y = i & 3, i >> 2
            k = WAVE[x * 11 + y * 5 + t & 63] * WAVE[x * 7 - y * 13 - (t >> 1) & 63] >> 8
            m = WAVE[y * 9 - x * 5 + (t >> 1) & 63]
            rest[i] = ((ar * m + br * (255 - m) >> 8) * k >> 8, (ag * m + bg * (255 - m) >> 8) * k >> 8, (ab * m + bb * (255 - m) >> 8) * k >> 8)
        return 200

    def rain(self, now):
        for p, start, c, _ in self.waves:
            for across, wait in ((0, 0), (1, 120), (3, 240), (2, 360)):  # a drop falls down each column, one after another
                t = now - start - wait
                if 0 <= t < 360:
                    i = t // 90 * 4 + (p + across & 3)
                    self.r[i], self.g[i], self.b[i] = c
        if self.waves and now - self.waves[0][1] > 720:
            self.waves.pop(0)
        return 10

    def comet(self, now):
        for p, start, c, _ in self.waves:
            step = (now - start) // 45
            home = RING.index(p) if p in RING else CORE.index(p) * 3 + 1
            if step < 6:  # two sparks race round the edge, one each way
                for at in (home + step, home - step):
                    i = RING[at % 12]
                    self.r[i], self.g[i], self.b[i] = c
            elif step < 9:  # and crash on the far side
                for at in (5, 6, 7):
                    i = RING[(home + at) % 12]
                    self.r[i] = self.g[i] = self.b[i] = 255
        if self.waves and now - self.waves[0][1] > 400:
            self.waves.pop(0)
        return 12

    def flip(self, now):
        r, g, b, power = self.r, self.g, self.b, 110 + (self.energy * 145 >> 8)
        for i in range(16):  # a checkerboard that swaps its two colours with every key and beat
            cr, cg, cb = self.colours[12 if (i % 4 + i // 4 + self.spin) & 1 else 3]
            r[i] += ((cr * power >> 8) - r[i]) * 100 >> 8
            g[i] += ((cg * power >> 8) - g[i]) * 100 >> 8
            b[i] += ((cb * power >> 8) - b[i]) * 100 >> 8
        return 0

    def snake(self, now):
        # It crawls through every key, and gets longer and faster the more you play.
        self.spin = spin = (self.spin + 3 + (self.energy >> 4)) & 511  # 32 to a key
        size = 3 + (self.energy >> 5)
        for n in range(size):
            i = PATH[((spin >> 5) - n) & 15]
            k = 255 - n * 200 // size
            cr, cg, cb = (255, 255, 255) if n == 0 else self.colours[i]
            self.r[i], self.g[i], self.b[i] = max(self.r[i], cr * k >> 8), max(self.g[i], cg * k >> 8), max(self.b[i], cb * k >> 8)
        return 5
