import SwiftUI

struct RGB: Equatable {
    var r = 0, g = 0, b = 0
    static let white = RGB(r: 255, g: 255, b: 255)
    init(r: Int = 0, g: Int = 0, b: Int = 0) { self.r = r; self.g = g; self.b = b }
    init(hue: Double) {
        let h = (hue - floor(hue)) * 6
        func part(_ d: Double) -> Int { let k = (h + d).truncatingRemainder(dividingBy: 6); return Int(255 * max(0, min(1, abs(k - 3) - 1))) }
        self.init(r: part(0), g: part(4), b: part(2))
    }
    var hex: String { String(format: "#%02X%02X%02X", r, g, b) }
    /// Lights look much brighter than their numbers, so lift the dark end on screen.
    func color(over dark: Double = 0.12) -> Color {
        func up(_ v: Int) -> Double { dark + (1 - dark) * pow(Double(v) / 255, 0.55) }
        return Color(.sRGB, red: up(r), green: up(g), blue: up(b))
    }
}

/// Music mode's light shows, as drawn on screen. The same steps as device/shows.py, so change both together.
final class LightShow {
    static let all: [(id: String, name: String)] = [
        ("shockwave", "Shockwave"), ("fireworks", "Fireworks"), ("lasers", "Lasers"), ("flood", "Flood"),
        ("vortex", "Vortex"), ("disco", "Disco"), ("equalizer", "Equalizer"), ("aurora", "Aurora"),
        ("rain", "Rain"), ("comet", "Comet"), ("flip", "Flip"), ("snake", "Snake"),
    ]
    private static let ring = [0, 1, 2, 3, 7, 11, 15, 14, 13, 12, 8, 4], core = [5, 6, 10, 9], path = [0, 1, 2, 3, 7, 6, 5, 9, 10, 11, 15, 14, 13, 12, 8, 4]
    private static let vivid = [(255, 0, 30), (255, 70, 0), (255, 170, 0), (120, 255, 0), (0, 255, 50), (0, 255, 190), (0, 140, 255), (30, 30, 255), (130, 0, 255), (255, 0, 200)]
        .map { RGB(r: $0.0, g: $0.1, b: $0.2) }
    private static func gap(_ p: Int, _ i: Int) -> Int {
        let x = Double(p % 4 - i % 4), y = Double(p / 4 - i / 4)
        return Int(32 * hypot(x, y))
    }
    private static let near: [[Int]] = (0..<16).map { p in (0..<16).map { gap(p, $0) } }
    private static let wave = (0..<64).map { Int(127.5 + 127.5 * sin(Double($0) * .pi / 32)) }
    private static let lasting = ["shockwave": 172, "fireworks": 222, "lasers": 190, "flood": 247, "vortex": 140, "disco": 256, "equalizer": 200, "rain": 205, "comet": 205, "flip": 256, "snake": 150, "aurora": 240]

    private struct Wave { let key: Int; var start: Int; let colour: RGB; var done: Int; var line: [(Int, Int)] = [] }
    private var r = [Int](repeating: 0, count: 16), g = [Int](repeating: 0, count: 16), b = [Int](repeating: 0, count: 16)
    private var name = "shockwave", colours = [RGB](repeating: RGB(), count: 16), rest = [RGB](repeating: RGB(), count: 16)
    private var waves: [Wave] = [], pops: [(at: Int, key: Int, colour: RGB)] = []
    private var bars = [0, 0, 0, 0], tops = [0, 0, 0, 0], pulse = 0, spin = 0, energy = 0, changed = 0, last = 0
    var levels = [0, 0, 0, 0]
    var down: Set<Int> = []
    private(set) var out = [RGB](repeating: RGB(), count: 16)

    static var now: Int { Int(Date().timeIntervalSinceReferenceDate * 1000) }

    func set(_ name: String, _ colours: [RGB]) {
        guard name != self.name || colours != self.colours else { return }
        self.name = name; self.colours = colours; rest = colours; waves = []; pops = []
    }

    func press(_ i: Int, _ now: Int = LightShow.now) {
        r[i] = 255; g[i] = 255; b[i] = 255
        energy = min(255, energy + 90)
        switch name {
        case "fireworks":
            let spots = (0..<16).filter { $0 != i }.map { (Self.near[i][$0] + .random(in: 0...40), $0) }.sorted { $0 < $1 }.prefix(11)
            for (n, s) in spots.enumerated() { pops.append((now + 50 + n * 42 + .random(in: 0...30), s.1, n % 4 == 3 ? .white : Self.vivid.randomElement()!)) }
            pops = Array(pops.sorted { $0.at < $1.at }.suffix(50))
        case "disco": shuffle(16)
        case "flip": spin += 1
        case "lasers":
            var w = Wave(key: i, start: now, colour: colours[i], done: 0)
            for k in 0..<16 where k != i {
                let x = abs(k % 4 - i % 4), y = abs(k / 4 - i / 4)
                if spin & 1 == 1 ? x == y : x == 0 || y == 0 { w.line.append((max(x, y) * 45, k)) }
            }
            spin += 1
            waves.append(w)
        case "comet", "rain", "shockwave", "flood", "aurora":
            waves.append(Wave(key: i, start: now, colour: colours[i], done: 1 << i))
            if name == "flood" { rest[i] = colours[i] }
        default: break
        }
        if waves.count > 8 { waves.removeFirst() }
    }

    func beat() {
        pulse = 255
        if name == "vortex" || name == "snake" { energy = min(255, energy + 45) }
        if name == "disco" { shuffle(8) }
        if name == "flip" { spin += 1 }
    }

    private func shuffle(_ n: Int) { for _ in 0..<n { rest[.random(in: 0..<16)] = Self.vivid.randomElement()! } }

    /// The 16 colours to show now. It moves on in steps of 25 ms, like the pad.
    func colours(at now: Int = LightShow.now) -> [RGB] {
        if now - last > 400 || now < last { last = now - 25 }
        while now - last >= 25 { last += 25; step(last) }
        return out
    }

    /// k/256 of v. (Swift does >> before *, Python after, so never write v * k >> 8 here.)
    private func of(_ v: Int, _ k: Int) -> Int { (v * k) >> 8 }
    private func light(_ i: Int, _ c: RGB, _ k: Int) { r[i] = max(r[i], of(c.r, k)); g[i] = max(g[i], of(c.g, k)); b[i] = max(b[i], of(c.b, k)) }
    private func put(_ i: Int, _ c: RGB, _ k: Int = 256) { r[i] = of(c.r, k); g[i] = of(c.g, k); b[i] = of(c.b, k) }

    private func step(_ now: Int) {
        let keep = Self.lasting[name] ?? 200
        if keep < 256 { for i in 0..<16 { r[i] = of(r[i], keep); g[i] = of(g[i], keep); b[i] = of(b[i], keep) } }
        pulse = of(pulse, 220)
        energy = of(energy, 250)
        let glow = draw(now) + (pulse >> 2)
        for i in 0..<16 {
            let on = down.contains(i), k = on ? 200 : glow, more = on ? 60 : 0
            out[i] = RGB(r: min(255, r[i] + of(rest[i].r, k) + more), g: min(255, g[i] + of(rest[i].g, k) + more), b: min(255, b[i] + of(rest[i].b, k) + more))
        }
    }

    private func spread(_ now: Int, slow: Int, life: Int) {
        for w in waves {
            let age = now - w.start, front = age >> slow, power = 255 - age * 255 / life
            guard power > 0, age >= 0 else { continue }
            for i in 0..<16 { let gap = abs(Self.near[w.key][i] - front); if gap < 32 { light(i, w.colour, ((32 - gap) * power) >> 5) } }
        }
        waves.removeAll { now - $0.start > life }
    }

    /// Adds the show's light and says how strongly the keys glow at rest.
    private func draw(_ now: Int) -> Int {
        switch name {
        case "fireworks":
            while let p = pops.first, p.at <= now { put(p.key, p.colour); pops.removeFirst() }
            return 8
        case "lasers":
            for w in waves {
                let age = now - w.start, k = age < 240 ? 256 : 130 + (Self.wave[(now / 9) & 63] >> 2)
                if age < 240 || down.contains(w.key) { for (at, i) in w.line where at <= age { put(i, w.colour, k) } }
            }
            waves.removeAll { now - $0.start >= 240 && !down.contains($0.key) }
            return 10
        case "flood":
            for n in waves.indices {
                let w = waves[n], front = ((now - w.start) * 9) >> 5
                for i in 0..<16 where w.done >> i & 1 == 0 && Self.near[w.key][i] <= front { waves[n].done |= 1 << i; put(i, w.colour); rest[i] = w.colour }
            }
            waves.removeAll { $0.done == 0xFFFF }
            return 26
        case "vortex":
            spin = (spin + 5 + (energy >> 3)) & 1023
            let power = 80 + of(energy, 175)
            for (keys, turn, step, arms) in [(Self.ring, spin, 85, (colours[12], colours[3])), (Self.core, 1023 - spin, 256, (colours[6], colours[9]))] {
                for n in keys.indices {
                    let at = (n * step + turn) & 1023
                    var k = 255 - (at >> 1 & 255)
                    k = of(of(of(k, k), k), power)
                    light(keys[(keys.count - n) % keys.count], at >> 9 == 0 ? arms.0 : arms.1, k)
                }
            }
            return 6
        case "disco":
            if now - changed > 700 || now < changed { changed = now; shuffle(4) }
            let power = 90 + of(energy, 165)
            for i in 0..<16 {
                r[i] += of(of(rest[i].r, power) - r[i], 80); g[i] += of(of(rest[i].g, power) - g[i], 80); b[i] += of(of(rest[i].b, power) - b[i], 80)
            }
            return 0
        case "equalizer":
            for col in 0..<4 {
                let v = max(levels[col], bars[col] - 12)
                bars[col] = v
                tops[col] = max(v, tops[col] - 4)
                for row in 0..<4 { let k = min(255, (v - row * 64) * 4), i = 12 - row * 4 + col; if k > 0 { light(i, colours[i], k) } }
                if tops[col] > 20 { let i = 12 - (min(tops[col], 255) >> 6) * 4 + col; light(i, .white, 121) }
            }
            return 6
        case "aurora":
            spread(now, slow: 3, life: 1400)
            let a = colours[12], c = colours[3], t = now >> 5
            for i in 0..<16 {
                let x = i & 3, y = i >> 2
                let k = of(Self.wave[(x * 11 + y * 5 + t) & 63], Self.wave[(x * 7 - y * 13 - (t >> 1)) & 63]), m = Self.wave[(y * 9 - x * 5 + (t >> 1)) & 63]
                func mixed(_ p: Int, _ q: Int) -> Int { of((p * m + q * (255 - m)) >> 8, k) }
                rest[i] = RGB(r: mixed(a.r, c.r), g: mixed(a.g, c.g), b: mixed(a.b, c.b))
            }
            return 200
        case "rain":
            for w in waves {
                for (across, wait) in [(0, 0), (1, 120), (3, 240), (2, 360)] {          // a drop falls down each column, one after another
                    let t = now - w.start - wait
                    if t >= 0, t < 360 { put(t / 90 * 4 + ((w.key + across) & 3), w.colour) }
                }
            }
            if let first = waves.first, now - first.start > 720 { waves.removeFirst() }
            return 10
        case "comet":
            for w in waves {
                let step = (now - w.start) / 45, home = Self.ring.firstIndex(of: w.key) ?? Self.core.firstIndex(of: w.key)! * 3 + 1
                if step < 6 { for at in [home + step, home - step] { put(Self.ring[(at + 12) % 12], w.colour) } }      // two sparks race round the edge, one each way
                else if step < 9 { for at in [5, 6, 7] { put(Self.ring[(home + at) % 12], .white) } }                  // and crash on the far side
            }
            if let first = waves.first, now - first.start > 400 { waves.removeFirst() }
            return 12
        case "flip":
            let power = 110 + of(energy, 145)
            for i in 0..<16 {                                                       // a checkerboard that swaps its two colours with every key and beat
                let c = colours[(i % 4 + i / 4 + spin) & 1 == 1 ? 12 : 3]
                r[i] += of(of(c.r, power) - r[i], 100); g[i] += of(of(c.g, power) - g[i], 100); b[i] += of(of(c.b, power) - b[i], 100)
            }
            return 0
        case "snake":
            // It crawls through every key, and gets longer and faster the more you play.
            spin = (spin + 3 + (energy >> 4)) & 511          // 32 to a key
            let size = 3 + (energy >> 5)
            for n in 0..<size { let i = Self.path[((spin >> 5) - n) & 15]; light(i, n == 0 ? .white : colours[i], 255 - n * 200 / size) }
            return 5
        default:
            spread(now, slow: 2, life: 700)
            return 16
        }
    }
}
