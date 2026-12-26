// The web page's side of tests/music/shows.swift and shows.py: the same presses, one line per frame.
import { readFileSync } from "node:fs";
import vm from "node:vm";
vm.runInThisContext(readFileSync(new URL("../../web/shows.js", import.meta.url), "utf8"));
const colours = Array.from({ length: 16 }, (_, i) => [i * 16, 255 - i * 15, i * 53 % 256]), out = [];
for (const name of ["shockwave", "lasers", "flood", "vortex", "equalizer", "aurora", "rain", "comet", "flip", "snake"]) {
  const s = new Show(name, colours);
  for (let n = 0; n < 240; n++) {
    const now = 100000 + n * 25;
    if (n === 4) { s.press(9, now); s.down = new Set([9]); }
    if (n === 14) s.down = new Set();
    if (n === 20) { s.press(2, now); s.down = new Set([2]); }
    if (n === 60) s.down = new Set();
    if (n > 80 && n % 7 === 0) s.press(n % 16, now);
    if (n % 19 === 0) s.beat();
    s.levels = [0, 1, 2, 3].map(k => n * (11 + k * 7) % 256);
    out.push(`${name} ${n} ${s.colorsAt(now).map(c => c.join(",")).join(" ")}`);
  }
}
console.log(out.join("\n"));
