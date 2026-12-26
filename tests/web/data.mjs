// Checks the layouts: the Windows starter that the installer copies is the web app's own, and a Mac layout turns into a Windows one and back.
import { readFileSync } from "node:fs";
import vm from "node:vm";
const read = p => readFileSync(new URL("../../" + p, import.meta.url), "utf8"), same = (a, b) => JSON.stringify(a) === JSON.stringify(b), bad = [];
vm.runInThisContext(read("web/data.js"));
if (!same(JSON.parse(read("device/config-windows.json")), Data.starter("windows"))) bad.push("device/config-windows.json isn't Data.starter('windows')");
const mac = Data.parse(read("device/config.json")), win = Data.convert(mac, "windows"), name = (c, i) => { const a = c.layers[0].keys[i].tap; return a.codes ? Data.describe(a.codes, c.system) : a.name; };
for (const [i, m, w] of [[0, "⌘C", "Ctrl+C"], [2, "⌘Z", "Ctrl+Z"], [3, "⇧⌘4", "Win+Shift+S"], [8, "Brave Browser", "Brave"], [12, "⌘S", "Ctrl+S"]]) if (name(mac, i) !== m || name(win, i) !== w || name(Data.convert(win, "mac"), i) !== m) bad.push(`key ${i}: ${name(mac, i)}, ${name(win, i)}, ${name(Data.convert(win, "mac"), i)}`);
for (const s of ["windows", "mac"]) for (const i of Data.ideas(s)) if (i.action.codes?.some(c => !(c > 0))) bad.push(`${s} idea ${i.name}`);
console.log(bad.length ? "  FAIL " + bad.join("\n  FAIL ") : "the layouts are right"); if (bad.length) process.exit(1);
