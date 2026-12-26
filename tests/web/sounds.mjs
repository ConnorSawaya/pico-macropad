// Renders every sound the web page makes, to compare with the Mac app's: node sounds.mjs <folder with the Mac's .f32 files>
import { readFileSync } from "node:fs";
import vm from "node:vm";
vm.runInThisContext(readFileSync(new URL("../../web/sounds.js", import.meta.url), "utf8"));
const dir = process.argv[2]; let bad = 0, slowest = 0;
for (const k of Sounds.KITS) {
  let worst = 0, where = "", t = performance.now();
  for (let n = 0; n < 16; n++) {
    const s = Sounds.render(k, n, 48000), b = readFileSync(`${dir}/${k.id}-${String(n).padStart(2, "0")}.f32`), mac = new Float32Array(b.buffer, b.byteOffset, b.byteLength / 4);
    if (mac.length !== s.l.length * 2) { console.log(`  ${k.id} ${k.labels[n]}: ${s.l.length} samples, the Mac app makes ${mac.length / 2}`); bad++; continue; }
    let e = 0; for (let i = 0; i < s.l.length; i++) e = Math.max(e, Math.abs(s.l[i] - mac[2 * i]), Math.abs(s.r[i] - mac[2 * i + 1]));
    if (e > worst) { worst = e; where = k.labels[n]; }
    if (!(e < 0.001)) bad++;
  }
  const ms = performance.now() - t; slowest = Math.max(slowest, ms / 16);
  console.log(`${k.id.padEnd(8)} differs by at most ${worst.toExponential(1)}${worst < 0.001 ? "" : "  <<<< " + where}   ${Math.round(ms)} ms`);
}
console.log(bad ? `${bad} sounds differ` : "the web page and the Mac app make the same sounds"); process.exit(bad ? 1 : 0);
