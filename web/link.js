// The connection to the pad: its USB serial port for talking, and its drive for storing settings.
(() => {
  "use strict";
  const TABLE = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? n >>> 1 ^ 0xEDB88320 : n >>> 1; return n; });
  const crc32 = bytes => { let c = -1; for (const b of bytes) c = c >>> 8 ^ TABLE[(c ^ b) & 255]; return (c ^ -1) >>> 0; };
  const bytes = text => new TextEncoder().encode(text);

  // What both the real pad and the pretend one offer: send(), and calls to onword and onstate.
  class Link {
    onword = () => {}; onstate = () => {};
    text = "";
    feed(text) {
      this.text += text;
      const lines = this.text.split("\n"); this.text = lines.pop();
      for (const line of lines) {
        const at = line.indexOf("@@"); if (at < 0) continue;                 // other text can come first on the line
        const [, word, rest] = line.slice(at + 2).trim().match(/^(\S+)\s*([\s\S]*)$/) || []; if (word) this.onword(word, rest);
      }
    }
  }

  const FILTER = { usbVendorId: 0x239A, usbProductId: 0x80F4 };              // CircuitPython on a Raspberry Pi Pico
  class PadLink extends Link {
    static get supported() { return "serial" in navigator; }
    // Shows the browser's list of devices. Only works from a click.
    static choose() { return navigator.serial.requestPort({ filters: [FILTER] }); }
    // A pad this page was allowed to use before.
    static async known() { return (await navigator.serial.getPorts()).find(p => { const i = p.getInfo(); return i.usbVendorId === FILTER.usbVendorId && i.usbProductId === FILTER.usbProductId; }); }
    async open(port) {
      await port.open({ baudRate: 115200, bufferSize: 65536 });
      try { await port.setSignals({ dataTerminalReady: true, requestToSend: true }); } catch { /* it may be on already */ }
      this.port = port; this.writer = port.writable.getWriter(); this.queue = Promise.resolve();
      this.listen(); this.onstate(true);
    }
    async listen() {
      const decoder = new TextDecoder(), port = this.port;
      while (port.readable && this.port === port) {
        this.reader = port.readable.getReader();
        try { for (;;) { const { value, done } = await this.reader.read(); if (done) break; this.feed(decoder.decode(value, { stream: true })); } } catch { /* unplugged, or a glitch: look again */ } finally { this.reader.releaseLock(); }
      }
      if (this.port === port) this.close();
    }
    send(message) { this.raw(JSON.stringify(message) + "\n"); }
    raw(text) { if (this.writer) { const w = this.writer; this.queue = this.queue.then(() => w.write(bytes(text))).catch(() => this.close()); } }
    async close() {
      const port = this.port; if (!port) return;
      this.port = null; this.text = "";
      try { await this.reader?.cancel(); } catch { /* already gone */ }
      try { this.writer.releaseLock(); } catch { /* already gone */ }
      this.writer = null;
      try { await port.close(); } catch { /* already gone */ }
      this.onstate(false);
    }
  }

  // A pretend pad, to try the page without one. It answers like device/code.py.
  class DemoPad extends Link {
    constructor(config) { super(); this.file = JSON.stringify(config); this.config = JSON.parse(this.file); this.layer = 0; this.log = []; }
    open() { this.on = true; this.onstate(true); this.say("ready"); }
    close() { this.on = false; this.onstate(false); }
    raw() {}
    say(...words) { setTimeout(() => this.on && this.feed("@@" + words.join(" ") + "\r\n")); }
    send(m) {
      this.log.push(m); const c = this.config;
      switch (m.cmd) {
        case "hello": return this.say("hi", 2);
        case "check": return this.say("crc", crc32(bytes(this.file)));
        case "get": { const { layers, ...top } = c; this.say("cfg", JSON.stringify(top)); for (const l of layers) this.say("cfgl", JSON.stringify(l)); this.say("cfgend"); return this.say("layer", this.layer); }
        case "key": c.layers[m.l].keys[m.k] = m.v; return this.say("ok");
        case "set": Object.assign(c, m.top); (m.names || []).forEach((n, i) => { c.layers[i].name = n; }); return this.say("ok");
        case "begin": this.config = { ...m.top, layers: [] }; return;
        case "part": c.layers.push(m.layer); return;
        case "end": this.layer = Math.min(this.layer, c.layers.length - 1); return this.say("ok");
        case "layer": this.layer = m.layer % c.layers.length; return this.say("layer", this.layer);
        case "test": case "music": return this.say("ok");
      }
    }
    write(name, text) { if (name === "config.json") this.file = text; }
  }

  // Remembers which folder is the pad's drive, so it needs choosing only once.
  const shelf = (mode, f) => new Promise((yes, no) => {
    const open = indexedDB.open("macro-pad", 1);
    open.onupgradeneeded = () => open.result.createObjectStore("handles");
    open.onerror = () => no(open.error);
    open.onsuccess = () => { try { const r = f(open.result.transaction("handles", mode).objectStore("handles")); r.onsuccess = () => yes(r.result); r.onerror = () => no(r.error); } catch (e) { no(e); } };
  });
  class Drive {
    static get supported() { return "showDirectoryPicker" in globalThis; }
    folder = null;
    // Shows the browser's folder window. Only works from a click.
    async choose() {
      const folder = await showDirectoryPicker({ id: "macropad", mode: "readwrite" });
      let info = ""; try { info = await (await (await folder.getFileHandle("boot_out.txt")).getFile()).text(); } catch { /* not a CircuitPython drive */ }
      if (!info.includes("raspberry_pi_pico")) throw new Error("wrong folder");
      this.folder = folder; try { await shelf("readwrite", s => s.put(folder, "drive")); } catch { /* it will ask again next time */ }
    }
    // The drive from last time. With ask, the browser may show its permission question: only from a click.
    async again(ask) {
      try {
        const folder = await shelf("readonly", s => s.get("drive")); if (!folder) return false;
        const state = ask ? await folder.requestPermission({ mode: "readwrite" }) : await folder.queryPermission({ mode: "readwrite" });
        if (state !== "granted") return false;
        await folder.getFileHandle("boot_out.txt"); this.folder = folder; return true;
      } catch { return false; }
    }
    async write(name, text) { const f = await (await this.folder.getFileHandle(name, { create: true })).createWritable(); await f.write(text); await f.close(); }
  }

  Object.assign(globalThis, { PadLink, DemoPad, Drive, crc32: text => crc32(bytes(text)) });
})();
