import AppKit
import ServiceManagement
import SwiftUI
import zlib

/// Everything the window shows, plus the work of keeping the pad in step with it.
final class Store: ObservableObject {
    static let shared = Store()
    /// The Pico's memory is small. 36 kB (6 layers, a 5-step macro on every key) is the most tested on the real pad.
    static let maxBytes = 36_000
    static let maxLayers = 6

    @Published var config = Config.starter { didSet { changed(from: oldValue) } }
    @Published var layer = 0 {
        didSet { if layer != oldValue, !quiet { link.send(["cmd": "layer", "layer": layer]) } }
    }
    @Published var selected = 0
    @Published var copied: PadKey?
    @Published var connected = false
    /// The pad knows we're here and sends us what to open, instead of typing it into Spotlight.
    @Published private(set) var instant = false
    private var lastHi = Date.distantPast
    @Published var down: Set<Int> = []
    private(set) var presses: [Int: Double] = [:]  // when each key last went down, for ripples
    @Published var testing = false { didSet { if testing != oldValue { link.send(["cmd": "test", "on": testing]); if testing { Music.shared.on = false } } } }
    /// A passing message. It clears itself, so an old one never hides "Saved".
    @Published var note = "" {
        didSet {
            guard !note.isEmpty else { return }
            let shown = note
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if self.note == shown { self.note = "" } }
        }
    }
    @Published var problem: String?
    enum SaveState { case saved, saving, failed }
    @Published private(set) var saveState = SaveState.saved
    @Published private(set) var loaded = false  // have we read this pad's settings yet
    @Published private(set) var undoStack: [Config] = []
    @Published private var saved = Data()       // what the pad has stored, as far as we know

    private let link = PadLink()
    private var quiet = false         // ignore changes that didn't come from the person
    private var board = ""            // the connected pad's ID, to pick the right drive
    private var greeted = false
    private var arriving: (top: String, layers: [String])?  // the pad's layout, on its way in pieces
    private var sent: Config?         // what the pad is running, so only differences need sending
    private var tooBig = false
    private var unreadable = false    // the pad's own settings are damaged: don't replace them unasked
    private var writing: (id: Int, data: Data)?             // being written, waiting for the pad to confirm it
    private var saves = 0, checks = 0
    private var alerted = false       // said once that saving fails: don't repeat it at every edit
    private var autosave: DispatchWorkItem?
    private let disk = DispatchQueue(label: "pad.save", qos: .userInitiated)
    private var lastEdit = Date.distantPast
    private var push: DispatchWorkItem?
    private var activity: NSObjectProtocol?

    var dirty: Bool { loaded && config.json != saved }
    var key: PadKey {
        get { config.layers[min(layer, config.layers.count - 1)].keys[selected] }
        set { config.layers[min(layer, config.layers.count - 1)].keys[selected] = newValue }
    }

    func start() {
        // Keeps macOS from slowing this app down in the background, so keys stay instant.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Listening to the macro pad")
        link.onConnect = { [weak self] in self?.connection($0, $1) }
        link.onLine = { [weak self] in self?.received($0, $1) }
        let music = Music.shared, core = music.player.core
        link.onKey = { core.key($0, down: $1) }
        music.send = { [link] in link.send($0) }
        link.start()
        // Keep checking in, so the pad never loses track of us.
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.checkIn() }
        RunLoop.main.add(t, forMode: .common)
        Apps.refresh()
        ShortcutsApp.refresh()
    }

    // MARK: Talking to the pad

    private func connection(_ on: Bool, _ id: String) {
        connected = on
        lost()
        writing = nil
        arriving = nil
        sent = nil
        greeted = false
        instant = false
        guard on else { return }
        board = id
        saveState = .saved
        // The pad says "ready" when it sees us; don't rely on it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.connected, !self.greeted { self.greet() } }
    }

    /// Keys that were down when the pad went away won't be reported as let go.
    private func lost() {
        for i in down { Music.shared.padKey(i, down: false) }
        down = []
        Music.shared.player.core.releaseAll()
    }

    private func checkIn() {
        guard connected, greeted else { return }
        if Date().timeIntervalSince(lastHi) > 12 {
            instant = false
            link.reconnect()  // no answer for a while: start over
        } else {
            link.send(["cmd": "hello"])
        }
    }

    private func greet() {
        greeted = true
        lastHi = Date()
        link.newLine()
        link.send(["cmd": "hello"])
        if testing { link.send(["cmd": "test", "on": true]) }
        Music.shared.sync()
        sent = nil
        if dirty { sendConfig(); scheduleSave(); return }
        arriving = nil
        link.send(["cmd": "get"])
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if self.connected, !self.loaded { self.cantRead() } }
    }

    private func received(_ word: String, _ rest: String) {
        switch word {
        case "ready": lost(); writing = nil; greet()
        case "hi": lastHi = Date(); if !instant { instant = true }
        case "down":
            guard let i = Int(rest), (0..<16).contains(i) else { return }
            presses[i] = Date().timeIntervalSinceReferenceDate
            down.insert(i)
            Music.shared.padKey(i, down: true)
            if testing { selected = i }
        case "up": if let i = Int(rest) { down.remove(i); Music.shared.padKey(i, down: false) }
        case "music": if rest == "off" { Music.shared.padLeft() } else { Music.shared.next() }
        case "open": if let a = try? JSONDecoder().decode(Action.self, from: Data(rest.utf8)) { open(a) }
        case "layer": if let n = Int(rest), config.layers.indices.contains(n) { quietly { layer = n } }
        case "cfg": arriving = (rest, [])
        case "cfgl": arriving?.layers.append(rest)
        case "cfgend": if let a = arriving { arriving = nil; arrived(a.top, a.layers) }
        case "crc": confirm(UInt(rest))
        case "error": trouble(rest)
        default: break
        }
    }

    /// The pad's own layout is here.
    private func arrived(_ top: String, _ layers: [String]) {
        guard !dirty else { return }
        let start = String(top.trimmingCharacters(in: .whitespaces).dropLast())
        let text = start + (start.count > 1 ? "," : "") + "\"layers\":[" + layers.joined(separator: ",") + "]}"
        guard let c = try? Config.parse(Data(text.utf8)) else { return cantRead() }
        quietly { layer = min(layer, c.layers.count - 1); config = c }
        sent = c
        saved = c.json
        unreadable = false
        loaded = true
        // Scroll keys follow the Mac's own scroll direction.
        let natural = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
        let hurried = c.spotlight_ms == 350  // the first version's wait: on a busy Mac the name went to the wrong window
        if c.natural != natural || hurried || c.system != "mac" {
            quietly { config.natural = natural; config.system = "mac"; if hurried { config.spotlight_ms = 700 } }
            sendConfig()
            scheduleSave()
        }
    }

    private func cantRead() {
        saved = config.json
        unreadable = true
        loaded = true
        problem = "The pad's settings couldn't be read, so this shows the starter layout. Nothing on the pad has changed. To replace it, change something here or choose Restore Starter Layout from the ⋯ menu."
    }

    private func trouble(_ text: String) {
        if text.contains("JSON") { return }  // half a line when connecting; we check in again anyway
        if text.contains("MemoryError") {
            tooBig = true
            sent = nil
            saveState = .failed
            problem = Self.tooBigText
        } else if text.contains("config.") {
            note = "The pad had trouble reading its settings"
        } else if text.contains("USB busy") {
            note = "The Mac wasn't ready for that key press"
        } else if text.contains("app running") {
            note = "That key needs this app"
        } else if text.contains("No keycode available") {
            note = "That text has a character the pad can't type"
        } else {
            note = "A key's action didn't work: \(text)"
        }
    }
    private static let tooBigText = "This layout is too big for the pad's memory, so it hasn't been saved. Remove a layer, or shorten some macros."

    /// Sends the pad what changed since last time, or everything if that's simpler.
    private func sendConfig() {
        push?.cancel()
        guard connected, loaded else { return }
        let new = config
        tooBig = new.json.count > Self.maxBytes
        if tooBig { saveState = .failed; problem = Self.tooBigText; return }
        defer { sent = new }
        if let old = sent, old.layers.count == new.layers.count {
            let changed = new.layers.indices.flatMap { l in (0..<16).filter { !same(old.layers[l].keys[$0], new.layers[l].keys[$0]) }.map { (l, $0) } }
            if changed.count <= 16 {
                for (l, k) in changed { link.send(["cmd": "key", "l": l, "k": k, "v": object(new.layers[l].keys[k])]) }
                let names = new.layers.map(\.name)
                if !same(old.top, new.top) || names != old.layers.map(\.name) {
                    link.send(["cmd": "set", "top": object(new.top), "names": names])
                }
                return
            }
        }
        link.send(["cmd": "begin", "top": object(new.top)])
        for l in new.layers { link.send(["cmd": "part", "layer": object(l)]) }
        link.send(["cmd": "end"])
        link.send(["cmd": "layer", "layer": layer])
    }

    private func object(_ v: some Encodable) -> Any { (try? JSONSerialization.jsonObject(with: Config.encode(v))) ?? [:] }
    private func same<T: Encodable>(_ a: T, _ b: T) -> Bool { Config.encode(a) == Config.encode(b) }

    func open(_ a: Action) {
        let ws = NSWorkspace.shared
        switch a.kind {
        case .app:
            guard let u = Apps.url(a.name ?? "") else { note = "Can't find an app called \(a.name ?? "")"; return }
            let c = NSWorkspace.OpenConfiguration()
            c.activates = true
            ws.openApplication(at: u, configuration: c)
        case .url:
            if let u = Self.address(a.url ?? ""), ws.open(u) { return }
            note = "Can't open \(a.url ?? "that address")"
        case .file:
            let u = URL(fileURLWithPath: ((a.path ?? "") as NSString).expandingTildeInPath)
            if !ws.open(u) { note = "Can't open \(u.lastPathComponent)" }
        case .shortcut:
            ShortcutsApp.run(a.name ?? "") { [weak self] in self?.note = $0 }
        case .music:
            if let k = a.name, !k.isEmpty { Music.shared.kitID = Kit.named(k).id }
            Music.shared.on = true
        default: break
        }
    }

    /// "example.com", "localhost:3000" and "mailto:me@example.com" all work without typing https://
    static func address(_ text: String) -> URL? {
        var s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        let own = ["mailto:", "tel:", "sms:", "facetime:", "file:", "x-apple."]
        if !s.contains("://"), !own.contains(where: s.lowercased().hasPrefix) {
            let host = s.prefix { !"/:?#".contains($0) }.lowercased()
            let local = host == "localhost" || host.hasSuffix(".local") || (!host.isEmpty && host.allSatisfy { $0.isNumber || $0 == "." })
            s = (local ? "http://" : "https://") + s
        }
        return URL(string: s)
    }

    // MARK: Editing

    private func quietly(_ change: () -> Void) {
        quiet = true
        change()
        quiet = false
    }

    private func changed(from old: Config) {
        guard !quiet, old.json != config.json else { return }
        if Date().timeIntervalSince(lastEdit) > 0.7 { remember(old) }
        lastEdit = Date()
        note = ""
        // Show the edit on the real keys right away, then store it once edits pause.
        scheduleSave()
        push?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.sendConfig() }
        push = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: w)
    }

    private func remember(_ c: Config) {
        undoStack.append(c)
        if undoStack.count > 100 { undoStack.removeFirst() }
    }

    func undo() {
        guard let c = undoStack.popLast() else { return }
        replace(c)
    }

    private func replace(_ c: Config, show: Int? = nil) {
        quietly { layer = max(0, min(show ?? layer, c.layers.count - 1)); config = c }
        lastEdit = .distantPast
        sendConfig()
        link.send(["cmd": "layer", "layer": layer])
        scheduleSave()
    }

    func load(_ c: Config, show: Int? = nil) {
        remember(config)
        if unreadable { saved = Data(); unreadable = false }  // asked for: now replacing the damaged file is right
        replace(c, show: show)
    }

    func swapKeys(_ a: Int, _ b: Int) { config.layers[layer].keys.swapAt(a, b); selected = b }

    func rename(_ n: Int, to name: String) {
        if config.layers.indices.contains(n), !name.isEmpty { config.layers[n].name = name }
    }

    func addLayer() {
        guard config.layers.count < Self.maxLayers else { return }
        var c = config
        c.layers.append(Layer(name: "Layer \(c.layers.count + 1)"))
        load(c, show: c.layers.count - 1)
    }

    func deleteLayer(_ n: Int) {
        guard config.layers.count > 1, config.layers.indices.contains(n) else { return }
        var c = config
        c.layers.remove(at: n)
        func fix(_ a: inout Action) {
            if a.kind == .layer, let l = a.layer, l >= 0 { a.layer = l == n ? -1 : (l > n ? l - 1 : l) }
            if var s = a.steps { for i in s.indices { fix(&s[i]) }; a.steps = s }
        }
        for l in c.layers.indices {
            for k in 0..<16 {
                fix(&c.layers[l].keys[k].tap)
                fix(&c.layers[l].keys[k].hold)
                if var d = c.layers[l].keys[k].double { fix(&d); c.layers[l].keys[k].double = d }
            }
        }
        load(c, show: n < layer ? layer - 1 : layer)
    }

    // MARK: Saving

    private func scheduleSave() {
        autosave?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        autosave = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }

    func saveAgain() {
        alerted = false
        if tooBig { problem = Self.tooBigText } else { save() }
    }

    /// Writes the settings to the pad's drive, then asks the pad to confirm what it has stored.
    func save() {
        autosave?.cancel()
        guard connected, dirty, !tooBig, writing == nil else { return }
        saves += 1
        let n = saves, data = config.json, id = board
        writing = (n, data)
        saved = Data()  // from here until it's confirmed, we can't be sure what is stored
        checks = 0
        saveState = .saving
        disk.async {
            let result = Result { try Self.write(data, "config.json", to: id) }
            DispatchQueue.main.async {
                guard self.writing?.id == n else { return }
                switch result {
                case .success:
                    self.link.send(["cmd": "check"])
                    DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
                        if self.writing?.id == n { self.failed("The pad didn't confirm the save.") }
                    }
                case .failure(let e): self.failed(e.localizedDescription)
                }
            }
        }
    }

    /// The pad's own drive. Other CircuitPython boards use the same name, so match the board's ID.
    private static func drive(of id: String) throws -> URL {
        let volumes = URL(fileURLWithPath: "/Volumes")
        let names = try FileManager.default.contentsOfDirectory(atPath: volumes.path).filter { $0.hasPrefix("CIRCUITPY") }.sorted()
        var denied: Error?
        for n in names {
            let u = volumes.appending(path: n)
            do {
                let info = try String(contentsOf: u.appending(path: "boot_out.txt"), encoding: .utf8)
                if info.contains("raspberry_pi_pico"), id.isEmpty || info.uppercased().contains("UID:" + id.uppercased()) { return u }
            } catch { denied = error }
        }
        throw denied ?? CocoaError(.fileNoSuchFile)
    }

    private static func write(_ data: Data, _ name: String, to id: String) throws {
        let fd = Darwin.open(try drive(of: id).appending(path: name).path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        let f = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try f.write(contentsOf: data)
        try f.synchronize()
        try f.close()
    }

    private func confirm(_ crc: UInt?) {
        guard let (n, data) = writing else { return }
        let want = data.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt(data.count)) }
        guard crc == UInt(want) else {
            // The file can take a moment to reach the pad: ask again a few times before giving up.
            checks += 1
            guard checks < 10 else { return failed("The pad's copy doesn't match.") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if self.writing?.id == n { self.link.send(["cmd": "check"]) } }
            return
        }
        writing = nil
        saved = data
        saveState = .saved
        alerted = false
        // Only now is it safe to replace the backup.
        let id = board
        disk.async { try? Self.write(data, "config.bak", to: id) }
        if dirty { scheduleSave() }  // edited again while saving
    }

    private func failed(_ why: String) {
        writing = nil
        saveState = .failed
        guard !alerted else { return }
        alerted = true
        problem = "Couldn't save to the pad: \(why)\n\nCheck that it's plugged in, then click Save Again. If macOS asked to let Macro Pad use removable drives, choose Allow. You can change that in System Settings › Privacy & Security › Files & Folders."
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "opensAtLogin")
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
            catch { problem = "Couldn't change the login setting: \(error.localizedDescription)" }
        }
    }

    /// Installing an update makes macOS forget this, so turn it on again if it was on. Switched off in System Settings, it stays off.
    func keepLoginSetting() {
        guard UserDefaults.standard.bool(forKey: "opensAtLogin"), Bundle.main.bundlePath.hasPrefix("/Applications/"),
              [.notRegistered, .notFound].contains(SMAppService.mainApp.status) else { return }
        try? SMAppService.mainApp.register()
        objectWillChange.send()
    }
}

/// Lists and runs the user's own shortcuts from Apple's Shortcuts app.
enum ShortcutsApp {
    private(set) static var names: [String] = []

    private static func tool(_ args: [String], done: @escaping (Bool, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = args
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return DispatchQueue.main.async { done(false, "") } }
            let d = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            DispatchQueue.main.async { done(p.terminationStatus == 0, String(decoding: d, as: UTF8.self)) }
        }
    }
    static func refresh(_ then: @escaping () -> Void = {}) {
        tool(["list"]) { ok, text in if ok { names = text.split(separator: "\n").map(String.init).sorted() }; then() }
    }
    static func run(_ name: String, failed: @escaping (String) -> Void) {
        guard !name.isEmpty else { return failed("No shortcut chosen for that key") }
        tool(["run", "--", name]) { ok, _ in if !ok { failed("The shortcut \(name) didn't finish") } }
    }
}

enum Apps {
    private(set) static var all = scan()
    static var names: [String] { all.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } }

    static func refresh() { all = scan() }

    private static func scan() -> [String: URL] {
        var found: [String: URL] = [:]
        let home = NSHomeDirectory()
        for d in ["/System/Library/CoreServices/Applications", "/System/Applications/Utilities", "/System/Applications", "/Applications/Utilities", "/Applications", home + "/Applications"] {
            let items = (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: d), includingPropertiesForKeys: nil)) ?? []
            for u in items where u.pathExtension == "app" { found[u.deletingPathExtension().lastPathComponent] = u }
            // Some apps come in a folder, like KiCad.
            for u in items where u.pathExtension.isEmpty && u.hasDirectoryPath && u.lastPathComponent != "Utilities" {
                for v in (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? [] where v.pathExtension == "app" {
                    let name = v.deletingPathExtension().lastPathComponent
                    if found[name] == nil { found[name] = v }
                }
            }
        }
        found["Finder"] = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        return found
    }

    private static var icons: [String: NSImage] = [:]
    static func icon(_ name: String) -> NSImage? {
        if let i = icons[name] { return i }
        guard let u = all[name] else { return nil }
        let i = NSWorkspace.shared.icon(forFile: u.path)
        i.size = NSSize(width: 128, height: 128)
        icons[name] = i
        return i
    }

    static func url(_ name: String) -> URL? {
        if let u = all[name], FileManager.default.fileExists(atPath: u.path) { return u }
        refresh()
        return all[name] ?? all.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}
