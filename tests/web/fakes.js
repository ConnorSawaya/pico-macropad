// A fake USB pad and a fake drive, in place of the browser's own, so the page can be tested without hardware.
globalThis.Fake = {
  real: { secure: isSecureContext, serial: "serial" in navigator, drive: "showDirectoryPicker" in globalThis }, errors: [], files: { "boot_out.txt": "Adafruit CircuitPython 11.0.1\nBoard ID:raspberry_pi_pico\n" }, busy: false, late: 0, version: 2, sent: [],
  plug(config) {
    let out; const port = {
      getInfo: () => ({ usbVendorId: 0x239A, usbProductId: 0x80F4 }), setSignals: async () => {},
      async open() {
        if (Fake.busy) throw new DOMException("Failed to open serial port.", "NetworkError");
        const pad = Fake.pad = new DemoPad(config); pad.on = true; let text = "";
        pad.feed = t => { if (Fake.version < 2) t = t.replace("@@hi 2", "@@hi"); try { const b = new TextEncoder().encode(t); out.enqueue(b.slice(0, 7)); out.enqueue(b.slice(7)); } catch { /* unplugged */ } };       // it arrives in pieces
        const send = pad.send.bind(pad); pad.send = m => { Fake.sent.push(m); if (m.cmd === "check") pad.file = Fake.late-- > 0 ? "old" : Fake.files["config.json"] || pad.file; send(m); };
        port.readable = new ReadableStream({ start: c => { out = c; } });
        port.writable = new WritableStream({ write: b => { text += new TextDecoder().decode(b); const lines = text.split("\n"); text = lines.pop(); for (const l of lines) if (l.trim()) pad.send(JSON.parse(l)); } });
        setTimeout(() => pad.say("ready"), 30);
      },
      async close() { port.readable = port.writable = null; },
      unplug() { Fake.pad.on = false; const r = out; port.readable = null; r.error(new DOMException("The device has been lost.", "NetworkError")); },
    };
    Fake.port = port; return port;
  },
};
addEventListener("error", e => Fake.errors.push(e.message)); addEventListener("unhandledrejection", e => Fake.errors.push(String(e.reason?.stack || e.reason)));
Object.defineProperty(navigator, "serial", { value: { requestPort: async () => { if (!Fake.port) throw new DOMException("No port selected by the user.", "NotFoundError"); return Fake.port; }, getPorts: async () => [], addEventListener() {} } });
globalThis.showDirectoryPicker = async () => ({ requestPermission: async () => "granted", queryPermission: async () => "granted", getFileHandle: async (name, o) => {
  if (!(name in Fake.files) && !o?.create) throw new DOMException("not there", "NotFoundError");
  return { getFile: async () => ({ text: async () => Fake.files[name] }), createWritable: async () => { let t; return { write: async x => { t = x; }, close: async () => { Fake.files[name] = t; } }; } };
} });
