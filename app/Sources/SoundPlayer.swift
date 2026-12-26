import AVFoundation
import CoreAudio
import os

/// A ready-made drum pattern: two bars of 16 steps. Each row is one sound, each digit how hard it hits.
struct Beat: Identifiable {
    let id: String, name: String, symbol: String
    var tempo = 120.0, swing = 0.0, kit = "club"
    var sounds: [Int] = [], rows: [String] = []

    static func named(_ id: String) -> Beat { all.first { $0.id == id } ?? all[0] }
    static let all = [
        Beat(id: "off", name: "Off", symbol: "speaker.slash"),
        Beat(id: "chill", name: "Chill", symbol: "cup.and.saucer.fill", tempo: 80, swing: 0.16, kit: "lofi", sounds: [0, 1, 2, 3], rows: [
            "9......7..8.....9......7..85....", "....9.......9.......9.......9..3", "6.4.6.4.6.4.6.4.6.4.6.4.6.4.6.44", "4..............................."]),
        Beat(id: "hiphop", name: "Hip-Hop", symbol: "figure.dance", tempo: 92, swing: 0.12, kit: "808", sounds: [1, 2, 4, 5], rows: [
            "9..6....8.9.....9..6....8.9..5..", "....9.......9.......9.......9...", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.66", "..............................4."]),
        Beat(id: "trap", name: "Trap", symbol: "flame.fill", tempo: 140, kit: "808", sounds: [0, 2, 4, 5, 3], rows: [
            "9.....7...8.....9..7......8..7..", "........9...............9.......", "6.6.6.6.6.666.6.6.6.6.6.66666.6.", "..............5.................", "........5...............5......."]),
        Beat(id: "house", name: "House", symbol: "opticaldisc.fill", tempo: 124, swing: 0.03, sounds: [0, 1, 4, 5, 6], rows: [
            "9...9...9...9...9...9...9...9.4.", "....8.......8.......8.......8...", "4..34..34..34..34..34..34..34.34", "..7...7...7...7...7...7...7...7.", "3222322232223222322232223222322."]),
        Beat(id: "dnb", name: "Drum & Bass", symbol: "bolt.fill", tempo: 172, sounds: [0, 2, 4, 7], rows: [
            "9.........8.....9.........8..6..", "....9.......9.......9..3....9...", "6.5.6.5.6.5.6.5.6.5.6.5.6.5.6.55", "4...4...4...4...4...4...4...4..."]),
        Beat(id: "rock", name: "Rock", symbol: "guitars", tempo: 112, sounds: [0, 2, 4, 11], rows: [
            "9.......9.9.....9.....7.9.9.....", "....9.......9.......9.......9.66", "7.5.7.5.7.5.7.5.7.5.7.5.7.5.7...", "6..............................."]),
        Beat(id: "latin", name: "Latin", symbol: "sun.horizon.fill", tempo: 96, sounds: [0, 2, 6, 8, 9], rows: [
            "9...9...9...9...9...9...9...9...", "...7..7....7..7....7..7....7..7.", "4.3.4.3.4.3.4.3.4.3.4.3.4.3.4.3.", "......5.......5.......5...5...5.", "..............................44"]),
        Beat(id: "techno", name: "Techno", symbol: "dot.radiowaves.left.and.right", tempo: 132, sounds: [0, 1, 4, 5, 10], rows: [
            "9...9...9...9...9...9...9...9.5.", "....7.......7.......7.......7.6.", "3535353535353535353535353535355.", "..8...8...8...8...8...8...8...8.", "4..4..4..4..4..44..4..4..4..4..4"]),
        Beat(id: "disco", name: "Disco", symbol: "circle.grid.hex.fill", tempo: 118, sounds: [0, 2, 4, 5, 8], rows: [
            "9...9...9...9...9...9...9...9...", "....8.......8.......8.......8.66", "5.5.5.5.5.5.5.5.5.5.5.5.5.5.5.5.", "..7...7...7...7...7...7...7...7.", "...4..4...4.4......4..4...4.4..."]),
        Beat(id: "funk", name: "Funk", symbol: "sunglasses.fill", tempo: 104, swing: 0.08, sounds: [0, 2, 4, 5, 10], rows: [
            "9..7..9...6.9...9..7..9...6..7..", "....9..3.3..9.......9..3.3..9..4", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6...", "..............................6.", "....4.......4.......4.......4..."]),
        Beat(id: "breaks", name: "Breakbeat", symbol: "tornado", tempo: 136, sounds: [0, 2, 4, 7, 11], rows: [
            "9.9.......99....9.9.......9.....", "....9..3.3..9..3....9..3.3....9.", "6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.6.", "4...4...4...4...4...4...4...4...", "5..............................."]),
    ]
}

/// Everything the audio thread touches. That thread must never wait: if the lock is taken it carries on and looks again a moment later.
final class SoundCore {
    struct Slot { var l: UnsafeMutablePointer<Float>?, r: UnsafeMutablePointer<Float>?, count = 0, release: Float = 0, chokes = -1 }
    struct Setup {
        var version = 0, rate = 48_000.0
        var echo: Float = 0, echoTime = 0.3, room: Float = 0
        var beat = false, arp = false, tempo = 120.0, swing = 0.0
    }
    private struct Voice { var slot = Slot(), at = 0, key = -1, gain: Float = 0, fade: Float = 1, step: Float = 1, version = 0 }
    private struct Event { var key = 0, down = false }

    static let keys = 16, lanes = 5, steps = 32
    private static let voices = 48, block = 1024, lines = 16, long = 1 << 17, lineSize = 1 << 14

    private let lock = os_unfair_lock_t.allocate(capacity: 1)
    // Shared, only with the lock held
    private var want = Setup(), eventCount = 0, live = false, wipe = false
    private let events = UnsafeMutablePointer<Event>.allocate(capacity: 128)
    private let wantSlots = UnsafeMutablePointer<Slot>.allocate(capacity: keys + lanes), wantPattern = UnsafeMutablePointer<UInt8>.allocate(capacity: lanes * steps)
    private var outBeats = 0, outHits = [Int](), outLevels = (0, 0, 0, 0), outOldest = 0, outQuiet = 0, outFrames = 0
    // The audio thread's own
    private var my = Setup(), mine = 0
    private let todo = UnsafeMutablePointer<Event>.allocate(capacity: 128)
    private let slots = UnsafeMutablePointer<Slot>.allocate(capacity: keys + lanes), pattern = UnsafeMutablePointer<UInt8>.allocate(capacity: lanes * steps)
    private let voice = UnsafeMutablePointer<Voice>.allocate(capacity: voices)
    private let held = UnsafeMutablePointer<Int>.allocate(capacity: keys)
    private let hits = UnsafeMutablePointer<Int>.allocate(capacity: 64)
    private let mix = UnsafeMutablePointer<Float>.allocate(capacity: block * 4)
    private let echoes = UnsafeMutablePointer<Float>.allocate(capacity: long * 2), rooms = UnsafeMutablePointer<Float>.allocate(capacity: lineSize * lines)
    private let soft = UnsafeMutablePointer<Float>.allocate(capacity: lines), size = UnsafeMutablePointer<Int>.allocate(capacity: lines), loss = UnsafeMutablePointer<Float>.allocate(capacity: lines)
    private let drift = UnsafeMutablePointer<Float>.allocate(capacity: lines), glideBy = UnsafeMutablePointer<Float>.allocate(capacity: lines)
    private let bands = UnsafeMutablePointer<Filter>.allocate(capacity: 4), level = UnsafeMutablePointer<Double>.allocate(capacity: 4)
    private var heldCount = 0, hitCount = 0, beats = 0, step = 0, untilStep = 0.0, arpAt = 0
    private var writeAt = 0, turn = 0.0, delay = 14_400, echoGain: Float = 0, roomGain: Float = 0, softL: Float = 0, softR: Float = 0, peak: Float = 0, quiet = 0

    init() {
        lock.initialize(to: os_unfair_lock())
        events.initialize(repeating: Event(), count: 128); todo.initialize(repeating: Event(), count: 128)
        for s in [wantSlots, slots] { s.initialize(repeating: Slot(), count: Self.keys + Self.lanes) }
        for p in [wantPattern, pattern] { p.initialize(repeating: 0, count: Self.lanes * Self.steps) }
        voice.initialize(repeating: Voice(), count: Self.voices); held.initialize(repeating: 0, count: Self.keys); hits.initialize(repeating: 0, count: 64)
        mix.initialize(repeating: 0, count: Self.block * 4); echoes.initialize(repeating: 0, count: Self.long * 2); rooms.initialize(repeating: 0, count: Self.lineSize * Self.lines)
        soft.initialize(repeating: 0, count: Self.lines); size.initialize(repeating: 1, count: Self.lines); loss.initialize(repeating: 0, count: Self.lines)
        drift.initialize(repeating: 0, count: Self.lines); glideBy.initialize(repeating: 0, count: Self.lines)
        bands.initialize(repeating: Filter(48_000), count: 4); level.initialize(repeating: 0, count: 4)
        outHits.reserveCapacity(64)
    }
    deinit {
        lock.deallocate(); events.deallocate(); todo.deallocate(); wantSlots.deallocate(); slots.deallocate(); wantPattern.deallocate(); pattern.deallocate()
        voice.deallocate(); held.deallocate(); hits.deallocate(); mix.deallocate(); echoes.deallocate(); rooms.deallocate()
        soft.deallocate(); size.deallocate(); loss.deallocate(); drift.deallocate(); glideBy.deallocate(); bands.deallocate(); level.deallocate()
    }

    private func locked<T>(_ f: () -> T) -> T { os_unfair_lock_lock(lock); defer { os_unfair_lock_unlock(lock) }; return f() }

    // MARK: From other threads

    /// Key 0 is the top left one.
    func key(_ i: Int, down: Bool, always: Bool = false) {
        locked { if always || live, eventCount < 128 { events[eventCount] = Event(key: i, down: down); eventCount += 1 } }
    }
    func releaseAll() { for i in 0..<Self.keys { key(i, down: false, always: true) } }
    /// Whether the pad's own keys play.
    func setLive(_ on: Bool) { locked { live = on } }

    /// Starts using new sounds. Notes still ringing keep the old ones until they end. Returns the version to compare with `oldest`.
    @discardableResult func load(_ s: Setup, keys: [Slot], drums: [Slot], rows: [[UInt8]]) -> Int {
        locked {
            let v = want.version + 1
            want = s; want.version = v
            for i in 0..<Self.keys { wantSlots[i] = i < keys.count ? keys[i] : Slot() }
            for i in 0..<Self.lanes {
                wantSlots[Self.keys + i] = i < drums.count ? drums[i] : Slot()
                for t in 0..<Self.steps { wantPattern[t * Self.lanes + i] = i < rows.count && t < rows[i].count ? rows[i][t] : 0 }
            }
            return v
        }
    }

    struct News { var beats = 0, hits: [Int] = [], levels = [0, 0, 0, 0], oldest = 0, quiet = 0.0, frames = 0 }
    /// What has happened since last time, for the lights.
    func news() -> News {
        locked {
            let n = News(beats: outBeats, hits: outHits, levels: [outLevels.0, outLevels.1, outLevels.2, outLevels.3], oldest: outOldest, quiet: Double(outQuiet) / max(1, want.rate), frames: outFrames)
            outHits.removeAll(keepingCapacity: true)
            return n
        }
    }

    /// Silence and a clean start, the next time sound is made.
    func reset() { locked { wipe = true; eventCount = 0; outQuiet = 0 } }

    // MARK: On the audio thread

    func render(_ frames: Int, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
        var n = 0
        while n < frames { let k = min(Self.block, frames - n); piece(k, l + n, r + n); n += k }
    }

    private func piece(_ n: Int, _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        var count = 0
        if os_unfair_lock_trylock(lock) {
            if wipe { wipe = false; clear() }
            if want.version != mine { adopt() }
            count = eventCount; eventCount = 0
            todo.update(from: events, count: count)
            outBeats = beats; outQuiet = quiet; outFrames = n
            for i in 0..<hitCount where outHits.count < 64 { outHits.append(hits[i]) }
            hitCount = 0
            func scaled(_ v: Double) -> Int { v < 0.0005 ? 0 : max(0, min(255, Int((20 * log10(v) + 40) * 255 / 34))) }
            outLevels = (scaled(level[0]), scaled(level[1]), scaled(level[2]), scaled(level[3]))
            var oldest = mine
            for i in 0..<Self.voices where voice[i].key >= 0 { oldest = min(oldest, voice[i].version) }
            outOldest = oldest
            os_unfair_lock_unlock(lock)
        }
        for i in 0..<count { handle(todo[i]) }
        mix.update(repeating: 0, count: Self.block * 4)
        var at = 0
        while at < n {
            var len = n - at
            if my.beat || my.arp {
                if untilStep <= 0 { tick() }
                len = min(len, max(1, Int(untilStep.rounded(.up))))
                untilStep -= Double(len)
            }
            play(at, len)
            at += len
        }
        finish(n, outL, outR)
    }

    private func clear() {
        for i in 0..<Self.voices { voice[i].key = -1 }
        heldCount = 0; hitCount = 0; step = 0; untilStep = 0; quiet = 0
        echoes.update(repeating: 0, count: Self.long * 2); rooms.update(repeating: 0, count: Self.lineSize * Self.lines); soft.update(repeating: 0, count: Self.lines)
    }

    private func adopt() {
        let old = my
        my = want; mine = want.version
        slots.update(from: wantSlots, count: Self.keys + Self.lanes)
        pattern.update(from: wantPattern, count: Self.lanes * Self.steps)
        if (my.beat && !old.beat) || (my.arp && !old.arp && !my.beat) { step = 0; untilStep = 0 }
        if old.rate != my.rate || old.version == 0 { for i in 0..<4 { bands[i] = Filter(my.rate) } }
        let scale = my.rate / 48_000, decay = 0.9 + 2.6 * Double(my.room)
        for i in 0..<Self.lines {
            size[i] = min(Self.lineSize - 64, Int((1433 + 199.3 * Double(i) + 9 * Double(i * i % 7)) * scale))
            loss[i] = Float(pow(10, -3 * Double(size[i]) / (decay * my.rate)))
        }
    }

    private func handle(_ e: Event) {
        let k = e.key
        if e.down {
            if heldCount < Self.keys { held[heldCount] = k; heldCount += 1 }
            if my.arp, !my.beat, heldCount == 1 { step = 0; untilStep = my.rate * 60 / my.tempo / 2; arpAt = 0 }
            start(k, slots[k], 0.5)
        } else {
            var kept = 0
            for i in 0..<heldCount where held[i] != k { held[kept] = held[i]; kept += 1 }
            heldCount = kept
            for i in 0..<Self.voices where voice[i].key == k && voice[i].step == 1 && voice[i].slot.release > 0 { voice[i].step = exp(-6.9 / voice[i].slot.release) }
        }
    }

    private func start(_ key: Int, _ s: Slot, _ gain: Float) {
        guard s.l != nil, s.count > 0 else { return }
        let quick = exp(-6.9 / Float(0.035 * my.rate))
        var free = 0, furthest = -1
        for i in 0..<Self.voices {
            if voice[i].key < 0 { free = i; furthest = Int.max; continue }
            if voice[i].key == key || voice[i].key == s.chokes { voice[i].step = min(voice[i].step, quick) }   // the same key again, or a hat that shuts
            if voice[i].at > furthest { furthest = voice[i].at; free = i }
        }
        voice[free] = Voice(slot: s, at: 0, key: key, gain: gain, fade: 1, step: 1, version: mine)
    }

    /// One sixteenth of a bar.
    private func tick() {
        let s = step
        if my.beat {
            for i in 0..<Self.lanes {
                let v = pattern[s * Self.lanes + i]
                if v > 0 { start(100 + i, slots[Self.keys + i], Float(v) / 9 * 0.55) }
            }
            if s % 4 == 0 { beats += 1 }
        }
        if my.arp, heldCount > 0, s % (my.tempo > 110 ? 2 : 1) == 0 {
            arpAt = (arpAt + 1) % heldCount
            let k = held[arpAt]
            start(k, slots[k], 0.5)
            if hitCount < 64 { hits[hitCount] = k; hitCount += 1 }
        }
        step = (s + 1) % Self.steps
        untilStep += my.rate * 60 / my.tempo / 4 * (s % 2 == 0 ? 1 + my.swing : 1 - my.swing)
    }

    /// Adds the playing sounds: keys go to the first pair of channels (with echo and reverb), drums to the second.
    private func play(_ from: Int, _ len: Int) {
        for i in 0..<Self.voices where voice[i].key >= 0 {
            let v = voice[i], n = min(len, v.slot.count - v.at), base = mix + (v.key >= 100 ? 2 * Self.block : 0) + from
            let l = v.slot.l! + v.at, r = v.slot.r! + v.at, a = base, b = base + Self.block
            var g = v.gain * v.fade
            if v.step == 1 { for j in 0..<n { a[j] += l[j] * g; b[j] += r[j] * g } }
            else {
                for j in 0..<n { a[j] += l[j] * g; b[j] += r[j] * g; g *= v.step }
                voice[i].fade = g / v.gain
            }
            voice[i].at += n
            if voice[i].at >= v.slot.count || voice[i].fade < 0.0005 { voice[i].key = -1 }
        }
    }

    /// Echo, reverb, levels, and a limiter so that nothing ever clips.
    private func finish(_ n: Int, _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        let kl = mix, kr = mix + Self.block, dl = mix + 2 * Self.block, dr = mix + 3 * Self.block
        let eL = echoes, eR = echoes + Self.long, wantDelay = max(1, min(Self.long - 1, Int(my.echoTime * my.rate)))
        let glide = Float(1 - exp(-1 / (0.02 * my.rate))), slow = Float(exp(-1 / (0.16 * my.rate))), damp: Float = 0.42
        var loudest: Float = 0, sums = (0.0, 0.0, 0.0, 0.0)
        turn += Double(n) / my.rate
        for i in 0..<Self.lines {
            let next = Float(12 + 9 * sin(turn * (0.55 + 0.071 * Double(i)) * 2 * .pi + Double(i) * 1.7) * my.rate / 48_000)
            glideBy[i] = (next - drift[i]) / Float(n)
        }
        for j in 0..<n {
            // Changing the echo's timing would click, so it fades out first.
            echoGain += ((delay == wantDelay ? my.echo : 0) - echoGain) * glide
            if delay != wantDelay, echoGain < 0.0008 { delay = wantDelay }
            roomGain += (my.room - roomGain) * glide
            let x = kl[j], y = kr[j], back = (writeAt - delay) & (Self.long - 1), here = writeAt & (Self.long - 1)
            let a = eL[back], b = eR[back]
            softL += (a - softL) * 0.4; softR += (b - softR) * 0.4
            eL[here] = (x + y) * 0.5 + softR * 0.42; eR[here] = softL * 0.8
            let dryL = x + a * echoGain, dryR = y + b * echoGain, input = (dryL + dryR) * 0.15
            // Reverb: loops of different lengths that feed each other, each drifting a little.
            var total: Float = 0, wl: Float = 0, wr: Float = 0
            for i in 0..<Self.lines {
                drift[i] += glideBy[i]
                let whole = Int(drift[i]), part = drift[i] - Float(whole), line = rooms + i * Self.lineSize, back = writeAt - size[i] - whole
                let out = line[back & (Self.lineSize - 1)] * (1 - part) + line[(back - 1) & (Self.lineSize - 1)] * part
                soft[i] += (out - soft[i]) * damp
                total += soft[i]
                let s: Float = i & 2 == 0 ? out : -out
                if i & 1 == 0 { wl += s } else { wr += s }
            }
            total *= 0.125
            for i in 0..<Self.lines { rooms[i * Self.lineSize + (writeAt & (Self.lineSize - 1))] = input * (i & 4 == 0 ? 1 : -1) + (soft[i] - total) * loss[i] }
            writeAt += 1
            var l = dryL + wl * roomGain + dl[j], r = dryR + wr * roomGain + dr[j]
            let m = Double(l + r) * 0.5
            sums.0 = max(sums.0, abs(bands[0].run(m, 110).low)); sums.1 = max(sums.1, abs(bands[1].run(m, 330, 0.3).band))
            sums.2 = max(sums.2, abs(bands[2].run(m, 1200, 0.3).band)); sums.3 = max(sums.3, abs(bands[3].run(m, 3200).high))
            let p = max(abs(l), abs(r))
            peak = max(p, peak * slow)
            if peak > 0.89 { let g = 0.89 / peak; l *= g; r *= g }
            loudest = max(loudest, p)
            outL[j] = l; outR[j] = r
        }
        let fall = pow(0.0025, Double(n) / my.rate)
        level[0] = max(sums.0, level[0] * fall); level[1] = max(sums.1, level[1] * fall)
        level[2] = max(sums.2, level[2] * fall); level[3] = max(sums.3 * 1.6, level[3] * fall)
        quiet = loudest < 0.0002 && !my.beat ? quiet + n : 0
    }
}

/// Runs the sound: makes the sounds, starts and stops the Mac's audio, and follows changes of speaker or headphones.
final class SoundPlayer {
    /// One block of memory with all of a kit's sounds, which the audio thread can read without any bookkeeping.
    private final class Bank {
        let memory: UnsafeMutablePointer<Float>
        private(set) var slots: [SoundCore.Slot] = []
        init(_ sounds: [Sound], _ kit: Kit, rate: Double) {
            memory = .allocate(capacity: max(1, sounds.reduce(0) { $0 + $1.l.count * 2 }))
            var at = memory
            for (n, s) in sounds.enumerated() {
                let l = at, r = at + s.l.count
                l.initialize(from: s.l, count: s.l.count); r.initialize(from: s.r, count: s.r.count)
                at = r + s.r.count
                slots.append(.init(l: l, r: r, count: s.l.count, release: kit.release.map { Float($0 * rate) } ?? 0, chokes: ["808", "club"].contains(kit.id) && n == 4 ? 5 : -1))
            }
        }
        deinit { memory.deallocate() }
    }

    struct Choice: Equatable { var kit = "neon", beat = "off", tempo = 120.0, arp = false }

    let core = SoundCore()
    /// Called on the main thread when the Mac can't play sound.
    var trouble: (String) -> Void = { _ in }
    /// Called on the main thread each time sound starts: is it going over Bluetooth, which is slow?
    var started: (Bool) -> Void = { _ in }
    private let queue = DispatchQueue(label: "music.sound", qos: .userInteractive)
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var choice = Choice(), loaded: Choice?, rate = 48_000.0, loadedRate = 0.0
    private var keys: Bank?, drums: Bank?, old: [(version: Int, bank: Bank)] = []
    private var wanted = false, bluetooth = false, volume: Float = 0.5, watching: NSObjectProtocol?

    func use(_ c: Choice) { queue.async { self.choice = c; if self.wanted { self.apply() } } }
    func setVolume(_ v: Double) { queue.async { self.volume = Float(v * v); if self.engine.isRunning { self.engine.mainMixerNode.outputVolume = self.volume } } }

    func start() {
        queue.async {
            self.wanted = true
            if !self.engine.isRunning { self.run() }
        }
    }

    func stop() {
        queue.async {
            self.wanted = false
            self.engine.stop()
            self.core.reset()
            // Free the memory, once the sound thread has certainly finished with it.
            self.queue.asyncAfter(deadline: .now() + 1) { if !self.wanted { self.old = []; self.keys = nil; self.drums = nil; self.loaded = nil } }
        }
    }

    /// Lets go of sounds that nothing plays any more.
    func tidy(_ oldest: Int) { queue.async { self.old.removeAll { $0.version < oldest } } }

    private func run() {
        if watching == nil {
            // Headphones plugged in, another speaker chosen: the engine stops and has to be set up again.
            watching = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                self?.queue.async { if self?.wanted == true { self?.run() } }
            }
        }
        engine.stop()
        core.reset()
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0, let format = AVAudioFormat(standardFormatWithSampleRate: hardware.sampleRate, channels: 2) else {
            return DispatchQueue.main.async { self.trouble("This Mac has no sound output right now") }
        }
        rate = hardware.sampleRate
        quickBuffers()
        apply()
        if let source { engine.detach(source) }
        let core = core
        let node = AVAudioSourceNode(format: format) { _, _, frames, list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            if b.count > 1, let l = b[0].mData?.assumingMemoryBound(to: Float.self), let r = b[1].mData?.assumingMemoryBound(to: Float.self) { core.render(Int(frames), l, r) }
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = volume
        engine.prepare()
        do {
            try engine.start()
            let slow = bluetooth
            DispatchQueue.main.async { self.started(slow) }
        } catch { DispatchQueue.main.async { self.trouble("The Mac couldn't start its sound: \(error.localizedDescription)") } }
    }

    /// Makes whatever sounds are new and hands them over.
    private func apply() {
        guard loaded != choice || loadedRate != rate else { return }
        let kit = Kit.named(choice.kit), beat = Beat.named(choice.beat), newRate = loadedRate != rate
        var retired: [Bank] = []
        if keys == nil || loaded?.kit != choice.kit || newRate {
            if let keys { retired.append(keys) }
            keys = Bank(kit.render(rate: rate), kit, rate: rate)
        }
        if beat.rows.isEmpty { if let drums { retired.append(drums) }; drums = nil }
        else if drums == nil || loaded?.beat != choice.beat || newRate {
            if let drums { retired.append(drums) }
            let from = Kit.named(beat.kit)
            drums = Bank(from.render(rate: rate, only: beat.sounds), from, rate: rate)
        }
        loaded = choice; loadedRate = rate
        let timed = !beat.rows.isEmpty || choice.arp
        let rows = beat.rows.map { $0.map { UInt8($0.wholeNumberValue ?? 0) } }
        let setup = SoundCore.Setup(rate: rate, echo: kit.echo / 100 * 1.5, echoTime: timed ? 45 / choice.tempo : kit.echoTime, room: kit.reverb / 100,
                                    beat: !beat.rows.isEmpty, arp: choice.arp, tempo: choice.tempo, swing: beat.swing)
        // Keys count from the top left, notes from the bottom left.
        let top = (0..<16).map { keys!.slots[Kit.note(for: $0)] }.map { s in var s = s; if s.chokes >= 0 { s.chokes = Kit.key(for: s.chokes) }; return s }
        let version = core.load(setup, keys: top, drums: drums?.slots ?? [], rows: rows)
        old += retired.map { (version - 1, $0) }
    }

    private static func ask<T>(_ object: AudioObjectID, _ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ value: T) -> T? {
        var v = value, size = UInt32(MemoryLayout<T>.size), at = AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(object, &at) else { return nil }
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(object, &at, 0, nil, &size, $0) } == noErr ? v : nil
    }
    private static var speaker: AudioDeviceID? { ask(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioDeviceID(0)) }

    /// Is the Mac muted, or turned all the way down?
    static var macIsSilent: Bool {
        guard let s = speaker else { return false }
        return ask(s, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, UInt32(0)) == 1
            || (ask(s, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput, Float32(1)) ?? 1) < 0.01
    }

    /// Asks for short buffers, so a key is heard within a few milliseconds. This only changes our own app's sound.
    private func quickBuffers() {
        guard let device = Self.speaker else { return }
        var frames = UInt32(rate > 50_000 ? 512 : 256), at = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSize, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(device, &at, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)
        let kind = Self.ask(device, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal, UInt32(0))
        bluetooth = kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE
    }
}
