import SwiftUI

/// Music mode: the pad's keys play sounds through the Mac, and its lights put on a show.
final class Music: ObservableObject {
    static let shared = Music()
    /// Pictures and tests keep their own settings.
    private static let store = ProcessInfo.processInfo.environment["MACROPAD_MUSIC"] == nil ? UserDefaults.standard : UserDefaults(suiteName: "local.macropad.test")!

    @Published var on = false { didSet { if on != oldValue { switched() } } }
    @Published var kitID: String { didSet { if kitID != oldValue { Self.store.set(kitID, forKey: "music.kit"); changed(); sync(); hello() } } }
    @Published var showID: String { didSet { if showID != oldValue { Self.store.set(showID, forKey: "music.show"); changed(); sync(); if on { hello() } } } }
    @Published var beatID: String {
        didSet {
            guard beatID != oldValue else { return }
            Self.store.set(beatID, forKey: "music.beat")
            if beatID != "off" { tempo = Beat.named(beatID).tempo }
            changed()
        }
    }
    @Published var tempo: Double { didSet { if tempo != oldValue { Self.store.set(tempo, forKey: "music.tempo"); changed() } } }
    /// Held keys play one after another, in time.
    @Published var arp: Bool { didSet { if arp != oldValue { Self.store.set(arp, forKey: "music.arp"); changed() } } }
    @Published var volume: Double { didSet { Self.store.set(volume, forKey: "music.volume"); player.setVolume(volume) } }
    /// Keys being played with the mouse.
    @Published private(set) var clicked: Set<Int> = []
    @Published private(set) var trouble = ""
    @Published private(set) var bluetooth = false
    @Published private(set) var macIsSilent = false

    let player = SoundPlayer(), show = LightShow()
    /// Sends the pad a message. Safe from any thread.
    var send: ([String: Any]) -> Void = { _ in }
    var kit: Kit { Kit.named(kitID) }

    private let ticks = DispatchQueue(label: "music.ticks", qos: .userInteractive)
    private var ticker: DispatchSourceTimer?
    private var lastBeats = 0, lastLevels = [0, 0, 0, 0], count = 0  // only used on `ticks`
    private var riff: [DispatchWorkItem] = [], rest: DispatchWorkItem?

    private init() {
        let s = Self.store
        s.register(defaults: ["music.kit": "neon", "music.show": "shockwave", "music.beat": "off", "music.tempo": 120.0, "music.arp": false, "music.volume": 0.75])
        kitID = Kit.named(s.string(forKey: "music.kit") ?? "").id
        showID = s.string(forKey: "music.show") ?? "shockwave"
        beatID = Beat.named(s.string(forKey: "music.beat") ?? "").id
        tempo = min(180, max(60, s.double(forKey: "music.tempo")))
        arp = s.bool(forKey: "music.arp")
        volume = min(1, max(0, s.double(forKey: "music.volume")))
        player.setVolume(volume)
        player.trouble = { [weak self] in self?.trouble = $0 }
        player.started = { [weak self] in self?.bluetooth = $0; self?.trouble = "" }
        changed()
    }

    // MARK: Playing

    /// A key on the pad went down or up. The sound has already started: PadLink tells the player directly.
    func padKey(_ i: Int, down: Bool) {
        guard on else { return }
        if down { show.down.insert(i); show.press(i) } else { show.down.remove(i) }
    }

    /// A key on the screen.
    func click(_ i: Int, down: Bool) {
        guard down != clicked.contains(i) else { return }
        if down { clicked.insert(i) } else { clicked.remove(i) }
        play(i, down: down)
    }

    private func play(_ i: Int, down: Bool) {
        player.core.key(i, down: down, always: true)
        if down { show.down.insert(i); show.press(i); if on { send(["cmd": "hit", "k": i]) } } else { show.down.remove(i) }
    }

    /// Plays a few notes, to show off a sound or a light show.
    func hello() {
        riff.forEach { $0.cancel() }
        for i in 0..<16 { play(i, down: false) }
        if !on {  // just listening: the sound runs for a moment
            player.start()
            rest?.cancel()
            let w = DispatchWorkItem { [weak self] in if self?.on == false { self?.player.stop() } }
            rest = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 7, execute: w)
        }
        riff = Kit.riff(kitID).flatMap { at, note, long in
            [(at, true), (at + long, false)].map { t, down in
                let w = DispatchWorkItem { [weak self] in self?.play(Kit.key(for: note), down: down) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12 + t, execute: w)
                return w
            }
        }
    }

    func next() {
        let all = Kit.all, i = all.firstIndex { $0.id == kitID } ?? 0
        kitID = all[(i + 1) % all.count].id
    }

    // MARK: Keeping the player and the pad in step

    private func switched() {
        riff.forEach { $0.cancel() }
        rest?.cancel()
        trouble = ""
        clicked = []
        show.down = []
        player.core.releaseAll()
        if on {
            macIsSilent = SoundPlayer.macIsSilent
            Store.shared.testing = false
            player.start()
        } else {
            send(["cmd": "music", "on": false])
            player.stop()
        }
        player.core.setLive(on)
        sync()
        tick()
    }

    private func changed() {
        player.use(.init(kit: kitID, beat: beatID, tempo: tempo, arp: arp))
        show.set(showID, kit.colours)
        tick()
    }

    /// Tells the pad what to show. Also called whenever the pad (re)connects.
    func sync() { if on { send(["cmd": "music", "on": true, "show": showID, "colors": kit.colours.map(\.hex)]) } }

    /// The pad ended music mode itself: all four corner keys were held.
    func padLeft() { on = false }

    /// Carries the beat, the arpeggio's notes and the loudness from the sound to the lights.
    private func tick() {
        ticker?.cancel()
        ticker = nil
        guard on else { return }
        let quick = beatID != "off" || arp || showID == "equalizer", levels = showID == "equalizer"
        let t = DispatchSource.makeTimerSource(queue: ticks)
        t.schedule(deadline: .now(), repeating: quick ? 0.01 : 1, leeway: quick ? .milliseconds(1) : .milliseconds(200))
        t.setEventHandler { [weak self] in self?.pass(levels, quick) }
        t.resume()
        ticker = t
    }

    private func pass(_ showLevels: Bool, _ quick: Bool) {
        let n = player.core.news()
        player.tidy(n.oldest)
        count += 1
        if n.beats != lastBeats {
            lastBeats = n.beats
            send(["cmd": "beat"])
            DispatchQueue.main.async { self.show.beat() }
        }
        for k in n.hits {
            send(["cmd": "hit", "k": k])
            DispatchQueue.main.async { self.show.press(k) }
        }
        if showLevels, count % 4 == 0, n.levels != lastLevels {
            lastLevels = n.levels
            send(["cmd": "eq", "v": n.levels])
            DispatchQueue.main.async { self.show.levels = n.levels }
        }
        if count % (quick ? 100 : 1) == 0 {
            let silent = SoundPlayer.macIsSilent
            DispatchQueue.main.async { if self.on, self.macIsSilent != silent { self.macIsSilent = silent } }
        }
        if n.quiet > 900 { DispatchQueue.main.async { if self.on { self.on = false } } }  // forgotten for 15 minutes: give the shortcuts back
    }
}

extension Kit {
    /// Key 0 is the top left one. Colours sweep from the bottom left to the top right.
    var colours: [RGB] { (0..<16).map { i in RGB(hue: hues.0 + (hues.1 - hues.0) * Double(3 - i / 4 + i % 4) / 6) } }

    /// (when, which sound, how long)
    static func riff(_ id: String) -> [(Double, Int, Double)] {
        func run(_ notes: [Int], _ gap: Double, _ long: Double) -> [(Double, Int, Double)] { notes.enumerated().map { (Double($0) * gap, $1, long) } }
        switch id {
        case "chords": return [(0, 0, 0.55), (0.6, 1, 0.55), (1.2, 2, 0.55), (1.8, 3, 1.0)]
        case "space", "choir", "strings": return [(0, 0, 2.6), (0.25, 5, 2.3), (0.5, 7, 2.0), (0.75, 9, 1.8)]
        case "acid": return [(0, 0, 0.12), (0.16, 0, 0.12), (0.32, 5, 0.3), (0.64, 0, 0.12), (0.8, 3, 0.12), (0.96, 8, 0.9)]
        case "guitar": return [(0, 0, 0.35), (0.4, 1, 0.18), (0.6, 2, 0.5), (1.15, 1, 0.18), (1.35, 0, 0.8)]
        case "organ":
            let chords: [[Int]] = [[0, 5, 7, 8], [4, 5, 7, 9], [3, 6, 8, 11]]
            return chords.enumerated().flatMap { i, c in c.map { (Double(i) * 0.6, $0, i == 2 ? 1.0 : 0.5) } }
        case "flute": return run([5, 7, 8, 10, 9, 8, 7, 5], 0.17, 0.16)
        case "taiko": return [(0, 0), (0.3, 0), (0.45, 3), (0.6, 4), (0.75, 3), (0.9, 0), (1.05, 5), (1.2, 5), (1.35, 4), (1.5, 12), (1.95, 8)].map { ($0.0, $0.1, 0.1) }
        case "808": return [(0, 0, 0.1), (0, 4, 0.1), (0.2, 4, 0.1), (0.4, 2, 0.1), (0.6, 4, 0.1), (0.7, 1, 0.1), (0.8, 5, 0.1), (1.0, 3, 0.1), (1.2, 10, 0.1), (1.35, 9, 0.1), (1.5, 8, 0.1)]
        case "club": return [(0, 0, 0.1), (0.12, 4, 0.1), (0.24, 5, 0.1), (0.48, 0, 0.1), (0.48, 1, 0.1), (0.72, 5, 0.1), (0.96, 0, 0.1), (0.96, 3, 0.1), (1.2, 5, 0.1), (1.44, 1, 0.1), (1.44, 11, 0.1)]
        case "lofi": return [(0, 0, 0.1), (0, 4, 1.2), (0, 8, 0.5), (0.35, 2, 0.1), (0.7, 1, 0.1), (0.7, 13, 0.3), (1.05, 2, 0.1), (1.4, 0, 0.1), (1.4, 5, 1.2), (1.4, 9, 0.5), (1.75, 14, 0.3), (2.1, 1, 0.1)]
        case "arcade": return [(0, 8, 0.1), (0.35, 9, 0.1), (0.6, 0, 0.1), (0.7, 2, 0.1), (0.8, 4, 0.1), (0.9, 5, 0.1), (1.1, 11, 0.1)]
        case "scifi": return [(0, 0, 0.1), (0.25, 0, 0.1), (0.5, 1, 0.1), (0.8, 8, 0.1), (1.7, 3, 0.1)]
        case "bells", "keys": return run([0, 3, 5, 7, 8, 10], 0.13, 0.9)
        case "harp": return run([0, 2, 4, 5, 7, 9, 10, 12, 14], 0.075, 1.4)
        case "marimba", "steel": return run([5, 7, 8, 5, 10, 8, 7, 5], 0.13, 0.2)
        default: return run([0, 5, 7, 8, 10, 8, 11, 12], 0.12, 0.16)
        }
    }
}
