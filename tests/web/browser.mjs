// Tests the web app in a real browser, as a file on disk: node tests/web/browser.mjs [folder for pictures]
// It uses Edge or Chrome, whichever is there, or the one in the BROWSER variable.
import { spawn } from "node:child_process"; import { existsSync, mkdtempSync, mkdirSync, rmSync, writeFileSync } from "node:fs"; import { tmpdir } from "node:os"; import { join } from "node:path"; import { pathToFileURL, fileURLToPath } from "node:url";
await import("./data.mjs");
const root = fileURLToPath(new URL("../../", import.meta.url)), pictures = process.argv[2], pf = [process.env["ProgramFiles(x86)"], process.env.ProgramFiles].filter(Boolean);
const app = [process.env.BROWSER, ...pf.map(p => join(p, "Microsoft/Edge/Application/msedge.exe")), ...pf.map(p => join(p, "Google/Chrome/Application/chrome.exe")), "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge", "/usr/bin/google-chrome", "/usr/bin/microsoft-edge"].find(p => p && existsSync(p));
if (!app) { console.log("no Edge or Chrome here"); process.exit(1); }
const profile = mkdtempSync(join(tmpdir(), "macropad-")), browser = spawn(app, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check", "--mute-audio", "--autoplay-policy=no-user-gesture-required", "--force-device-scale-factor=2", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const wait = ms => new Promise(r => setTimeout(r, ms)), done = async code => { browser.kill(); await wait(800); try { rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); } catch { /* still in use */ } process.exit(code); };
setTimeout(() => { console.log("took too long"); done(1); }, 150000).unref();
const address = await new Promise((yes, no) => { let t = ""; browser.stderr.on("data", d => { t += d; const m = t.match(/ws:\/\/\S+/); if (m) yes(m[0]); }); browser.on("exit", c => no(new Error("the browser stopped: " + c + t))); });
const ws = new WebSocket(address), calls = new Map(); let id = 0; await new Promise(r => ws.addEventListener("open", r));
ws.addEventListener("message", e => { const m = JSON.parse(e.data), c = calls.get(m.id); if (m.method === "Runtime.exceptionThrown") console.log("  page error:", (m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text).split("\n").slice(0, 3).join(" ")); if (c) { calls.delete(m.id); m.error ? c[1](new Error(m.error.message)) : c[0](m.result); } });
const call = (method, params = {}, sessionId) => new Promise((yes, no) => { calls.set(++id, [yes, no]); ws.send(JSON.stringify({ id, method, params, sessionId })); });
const open = async (url, width = 1280, height = 860) => { const { targetId } = await call("Target.createTarget", { url: "about:blank" }), { sessionId } = await call("Target.attachToTarget", { targetId, flatten: true }), page = { call: (m, p) => call(m, p, sessionId), run: async x => (await call("Runtime.evaluate", { expression: x, awaitPromise: true, returnByValue: true }, sessionId)).result.value }; await page.call("Runtime.enable"); await page.call("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 2, mobile: false }); await page.call("Page.navigate", { url }); return page; };
const { product } = await call("Browser.getVersion"); console.log(product, "on", process.platform);
const file = p => pathToFileURL(join(root, p)).href, test = await open(file("tests/web/run.html"));
let title = ""; while (!/PASSED|FAILED/.test(title)) { await wait(300); title = await test.run("document.title") || ""; }
const result = JSON.parse(await test.run("JSON.stringify(RESULT)")); console.log(result.bad.length ? result.bad.map(b => "  FAIL " + b).join("\n") : `the web app passed (${result.sent.length} messages to the pad)`);
if (pictures) {
  mkdirSync(pictures, { recursive: true }); writeFileSync(join(pictures, "messages.json"), JSON.stringify(result.sent));
  for (const [name, w, h, script] of [["keys", 1280, 860, "App.DO.layer(0)"], ["music", 1280, 860, "App.player.volume = 0; App.setMusic(true); [9, 2, 4].forEach(k => App.press(k, true))"], ["phone", 400, 820, "0"]]) {
    const p = await open(file("web/index.html") + "?demo&system=windows", w, h); await wait(1200); await p.run(script + "; 0"); await wait(300);
    writeFileSync(join(pictures, name + ".png"), Buffer.from((await p.call("Page.captureScreenshot", { format: "png" })).data, "base64"));
  }
}
await done(result.bad.length ? 1 : 0);
