// Clicks through the page like a person would. Run by browser.mjs.
(async () => {
  "use strict";
  const { st, DO } = App, $ = s => document.querySelector(s), wait = ms => new Promise(r => setTimeout(r, ms)), status = () => $("#status").textContent;
  const until = async (f, what, ms = 6000) => { for (const end = Date.now() + ms; Date.now() < end; await wait(20)) if (f()) return true; bad.push("never happened: " + what + " | " + status()); return false; };
  const bad = [], ok = (x, what) => { if (!x) bad.push(what); }, click = s => { const e = $(s); if (!e) return bad.push("nothing to click: " + s); e.click(); };
  const type = (s, v) => { const e = $(s); if (!e) return bad.push("nothing to type in: " + s); if (e.type === "checkbox") e.checked = v; else e.value = v; e.dispatchEvent(new Event("input", { bubbles: true })); };
  const key = n => st.cfg.layers[st.layer].keys[n], onPad = () => JSON.stringify(Fake.pad.config) === JSON.stringify(st.cfg), last = cmd => [...Fake.sent].reverse().find(m => m.cmd === cmd), press = (code, mods = {}) => dispatchEvent(new KeyboardEvent("keydown", { code, key: code, bubbles: true, cancelable: true, ...mods }));
  try {
    ok(Fake.real.secure && Fake.real.serial && Fake.real.drive, "the browser allows USB and drives on this page: " + JSON.stringify(Fake.real));
    ok(!$("#hello").hidden && /Plug in/.test($("#hello").textContent), "a welcome is shown");
    // connecting
    click("#hello [data-do=connect]"); await wait(80); ok(!st.on, "closing the browser's list does nothing");
    const layout = Data.parse(JSON.stringify(Data.starter("windows"))); layout.layers.push(Data.layer("Games")); layout.effect = "wave";
    Fake.plug(layout); Fake.busy = true; click("#hello [data-do=connect]"); await until(() => /Something else is using/.test(status()), "a message when the pad is busy"); Fake.busy = false; st.note = "";
    click("#connect"); await until(() => st.loaded, "the layout arrives"); ok(JSON.stringify(st.cfg) === JSON.stringify(layout) && $("#hello").hidden, "the pad's own layout is shown"); ok(Fake.sent.some(m => m.cmd === "hello" && m.open === false), "it tells the pad it can't open things");
    st.asked = true;
    // a key: color, name, app, and saving through the drive
    click('[data-key="5"]'); click('#panel [data-do=color][data-arg="#FF0078"]'); ok(key(5).color === "#FF0078", "a swatch colors the key"); type("#name", "Spot <img src=x onerror=boom()>"); click('#panel [data-do=kind][data-arg=app]'); type('[data-set="a.name"]', "Spotify"); type("#name", "Tunes <b>&");
    ok(key(5).tap.type === "app" && key(5).tap.name === "Spotify", "an app action"); ok($('[data-key="5"] .name').textContent === "Tunes <b>&" && !$("#keys b, #keys img"), "names are text, never page code");
    await until(() => onPad(), "the change shows on the pad"); ok(last("key").k === 5, "only that key was sent"); await until(() => /not saved yet/.test(status()), "it says that it isn't stored yet");
    Fake.files["boot_out.txt"] = "something else"; click("#status [data-do=drive]"); await until(() => /CIRCUITPY/.test(status()), "a wrong folder is refused"); ok(!App.drive.folder, "and not used"); Fake.files["boot_out.txt"] = "raspberry_pi_pico"; st.note = "";
    Fake.late = 2; DO.drive(); await until(() => /Saved to pad/.test(status()), "it saves, even when the file is slow to arrive", 9000); ok(Fake.files["config.json"] === JSON.stringify(st.cfg) && Fake.files["config.bak"] === Fake.files["config.json"], "the file and its spare copy are right");
    // every kind of action
    for (const [kind, set, check] of [["url", () => type('[data-set="a.url"]', " https://example.com/a "), a => a.url === "https://example.com/a"], ["file", () => type('[data-set="a.path"]', '"C:\\My files\\a.txt"'), a => a.path === "C:\\My files\\a.txt"], ["text", () => { type('[data-set="a.text"]', "“hi” – there…"); type("#enter", true); }, a => a.text === '"hi" - there...' && a.enter], ["media", () => click('#panel [data-do=code][data-arg="181"]'), a => a.code === 181], ["mouse", () => click('#panel [data-do=code][data-arg="16"]'), a => a.code === 16], ["layer", () => { type("#goto", "1"); type("#momentary", true); }, a => a.layer === 1 && a.momentary], ["music", () => type("#sound", "808"), a => a.name === "808"], ["none", () => {}, a => a.type === "none"]]) { click(`#panel [data-do=kind][data-arg=${kind}]`); set(); ok(key(5).tap.type === kind && check(key(5).tap), kind + " " + JSON.stringify(key(5).tap)); }
    // recording a shortcut, and the buttons for ones that can't be recorded
    click("#panel [data-do=kind][data-arg=keys]"); click("#panel [data-do=record]"); press("ShiftLeft", { key: "Shift", shiftKey: true }); press("KeyK", { ctrlKey: true, shiftKey: true }); ok(Data.describe(key(5).tap.codes, "windows") === "Ctrl+Shift+K", "recorded " + key(5).tap.codes);
    click('#panel [data-do=mod][data-arg="224"]'); click('#panel [data-do=mod][data-arg="227"]'); type('[data-set=mainkey]', "22"); ok(Data.describe(key(5).tap.codes, "windows") === "Win+Shift+S", "built with buttons " + Data.describe(key(5).tap.codes, "windows"));
    // double tap and hold, with a repeat
    click("#panel [data-do=when][data-arg=double]"); click("#panel [data-do=kind][data-arg=text]"); type('[data-set="a.text"]', "twice"); ok(key(5).double?.text === "twice", "double tap"); click("#panel [data-do=kind][data-arg=none]"); ok(!("double" in key(5)), "and none again"); click("#panel [data-do=when][data-arg=hold]"); click("#panel [data-do=kind][data-arg=media]"); type("#repeat", true); ok(key(5).hold.repeat, "repeat while held");
    // a macro
    click("#panel [data-do=when][data-arg=tap]"); click("#panel [data-do=kind][data-arg=macro]"); type("[data-set=addstep]", "app"); type('.in [data-set="a.name"]', "Notepad"); type("[data-set=addstep]", "wait"); type("#ms", "900"); type("[data-set=addstep]", "text"); type('.in [data-set="a.text"]', "hello"); click('#panel [data-do=stepup][data-arg="2"]'); click('#panel [data-do=stepdrop][data-arg="2"]');
    ok(JSON.stringify(key(5).tap.steps) === '[{"type":"app","name":"Notepad"},{"type":"text","text":"hello","enter":false}]', "macro steps " + JSON.stringify(key(5).tap.steps));
    // ideas
    click("#panel [data-do=ideas]"); type("#ideas input", "clipboard"); click("#ideas .list button"); ok(key(5).name === "Clipboard history" && Data.describe(key(5).tap.codes, "windows") === "Win+V", "an idea sets the key"); ok(!$("#ideas").open, "and closes the list");
    // lights
    click("#tabs [data-arg=Lights]"); click("#panel [data-do=effect][data-arg=rainbow]"); type("#speed", "7.5"); type("#brightness", "31"); click('#panel [data-do=theme][data-arg="Prism"]'); type("#sleep", "10"); type("#fade", false); ok(st.cfg.effect === "rainbow" && st.cfg.speed === 7.5 && st.cfg.brightness === 31 && key(15).color === Data.THEMES[7][1][15] && st.cfg.sleep_min === 10 && !st.cfg.fade, "lights");
    await until(() => onPad(), "all of it reaches the pad"); const before = JSON.stringify(st.cfg); click("#panel [data-do=effect][data-arg=off]"); await wait(20); click("#undo"); await wait(20); ok(st.cfg.effect !== "off", "undo"); ok(before.length > 0, "");
    // layers: add, name, delete, and links between them follow
    click("#layers [data-do=addlayer]"); ok(st.cfg.layers.length === 3 && st.layer === 2, "a new layer"); click("#tabs [data-arg=Pad]"); type("[data-set=layername]", "Work"); ok(st.cfg.layers[2].name === "Work", "its name"); DO.layer(0); st.cfg.layers[0].keys[0].tap = { type: "layer", layer: 2 }; DO.layer(1); click("#panel [data-do=droplayer]"); ok(st.cfg.layers.length === 2 && st.cfg.layers[0].keys[0].tap.layer === 1, "links to layers follow when one goes"); await until(() => onPad(), "the pad has the same layers");
    // to a Mac and back
    const shot = () => Data.describe(st.cfg.layers[0].keys[3].tap.codes, st.cfg.system); DO.layer(0); DO.system("mac"); ok(st.cfg.system === "mac" && shot() === "⇧⌘4" && st.cfg.natural, "Mac shortcuts " + shot()); DO.system("windows"); ok(shot() === "Win+Shift+S" && !st.cfg.natural, "and Windows ones " + shot()); click('#panel [data-do=rotate][data-arg="2"]'); ok(st.cfg.rotate === 2, "rotated");
    // unplugged, changed, and plugged in again: the change isn't lost
    await until(() => /Saved to pad/.test(status()), "saved", 9000); Fake.port.unplug(); await until(() => !st.on, "it notices the pad is gone"); DO.tab("Key"); DO.color("#00D2C8"); await until(() => /will be sent when it's back/.test(status()), "a message about the change");
    Fake.plug(JSON.parse(Fake.files["config.json"])); click("#connect"); await until(() => st.on && onPad(), "the change arrives after plugging in again"); ok(key(st.key).color === "#00D2C8", "with the new color"); await until(() => /Saved to pad/.test(status()), "and is saved", 9000);
    // presses on the pad, test mode, errors and older software
    Fake.pad.say("down", 7); await until(() => st.down.has(7), "a press lights up here"); await wait(60); ok($('[data-key="7"]').classList.contains("down"), "and is shown"); Fake.pad.say("up", 7); await until(() => !st.down.size, "and goes out"); click("#test"); Fake.pad.say("down", 11); await until(() => st.key === 11, "test mode finds the key"); Fake.pad.say("up", 11); click("#test"); Fake.pad.say("error", "ValueError('No keycode available for character é')"); await until(() => /can't type/.test(status()), "errors are explained"); st.note = "";
    Fake.version = 1; Fake.pad.say("hi", 2); await until(() => /older software/.test(status()), "older software is noticed"); Fake.version = 2; Fake.pad.say("hi", 2); await until(() => !/older/.test(status()), "and newer again");
    // music mode, silently
    const { player, tune } = App; player.volume = tune.volume = 0; click("#music"); await until(() => player.ctx?.state === "running", "sound starts"); await until(() => last("music")?.on && last("music").colors.length === 16, "the pad is told");
    Fake.pad.say("down", 0); await until(() => player.voices.length, "a key plays"); ok(player.voices[0].n === 12, "the top left key plays sound 12: " + player.voices[0].n); Fake.pad.say("up", 0);
    DO.tab("Music"); click("#panel [data-do=beat][data-arg=house]"); await until(() => Fake.sent.filter(m => m.cmd === "beat").length > 1, "beats reach the pad"); type("#arp", true); Fake.pad.say("down", 5); Fake.pad.say("down", 6); await until(() => Fake.sent.filter(m => m.cmd === "hit").length > 2, "an arpeggio plays and reaches the pad"); Fake.pad.say("up", 5); Fake.pad.say("up", 6); type("#arp", false);
    click("#panel [data-do=show][data-arg=equalizer]"); await until(() => Fake.sent.some(m => m.cmd === "eq" && Math.max(...m.v) > 60), "the equalizer moves"); Fake.pad.say("music", "next"); await until(() => tune.kit !== "neon", "the pad asks for the next sound"); Fake.pad.say("open", '{"type": "music", "name": "arcade"}'); await until(() => tune.kit === "arcade", "a key picks a sound");
    for (const k of Sounds.KITS) { const b = player.sound(k, 5); if (!(b.length > 1000)) bad.push(k.id + " makes no sound"); } for (const [s] of Show.LIST) { DO.show(s); await wait(30); } Fake.pad.say("music", "off"); await until(() => !st.music, "the pad ends music mode"); click("#panel [data-do=beat][data-arg=off]");
    ok(!Fake.errors.length, "page errors: " + Fake.errors.join(" ; "));
  } catch (e) { bad.push("stopped: " + (e.stack || e)); }
  globalThis.RESULT = { bad, sent: Fake.sent, start: null }; document.title = bad.length ? "FAILED" : "PASSED";
})();
