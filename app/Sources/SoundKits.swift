import Foundation

/// One sound, left and right.
struct Sound { var l: [Float], r: [Float] }

/// A sound profile: 16 sounds and the colours that go with them.
struct Kit: Identifiable {
    let id: String, name: String, symbol: String
    /// Hues (0-1) from the bottom left key to the top right one.
    let hues: (Double, Double)
    /// What each key plays, bottom left first.
    let labels: [String]
    /// One-shots play to the end; other sounds fade when the key is let go, over this many seconds.
    var release: Double?
    var reverb: Float = 18, echo: Float = 0, echoTime = 0.28
    /// Makes sound n (bottom left is 0, going right and up).
    let make: (Int, Synth) -> Sound

    /// Which of the 16 sounds a key plays: key 0 is the top left one, sound 0 is on the bottom left. It works both ways round.
    static func note(for key: Int) -> Int { (3 - key / 4) * 4 + key % 4 }
    static func key(for n: Int) -> Int { note(for: n) }

    static func note(_ midi: Int) -> String {
        ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"][midi % 12] + String(midi / 12 - 1)
    }
}

/// A small synthesizer. Every sound in the app is made here, from scratch.
final class Synth {
    let rate: Double
    private var seed: UInt64
    init(rate: Double, seed: Int) { self.rate = rate; self.seed = UInt64(seed + 1) &* 0x9E3779B97F4A7C15 }

    /// White noise, -1 to 1.
    func noise() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(Int64(bitPattern: seed)) / Double(Int64.max)
    }

    /// Runs f for every sample and collects left and right.
    func sound(_ seconds: Double, _ f: (Double) -> (Double, Double)) -> Sound {
        let n = Int(seconds * rate), tail = Int(0.012 * rate)
        var s = Sound(l: [Float](repeating: 0, count: n), r: [Float](repeating: 0, count: n))
        for i in 0..<n {
            let (l, r) = f(Double(i) / rate), end = min(1, Double(n - i) / Double(tail))
            s.l[i] = Float(l * end); s.r[i] = Float(r * end)
        }
        return s
    }
    func mono(_ seconds: Double, _ f: (Double) -> Double) -> Sound { sound(seconds) { let v = f($0); return (v, v) } }

    static func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
}

/// An oscillator that keeps its place, so its pitch can move. Saw and square are smoothed to avoid harsh aliasing.
struct Osc {
    var p = 0.0
    let rate: Double
    init(_ rate: Double, _ start: Double = 0) { self.rate = rate; p = start.truncatingRemainder(dividingBy: 1) }
    private static func edge(_ t: Double, _ dt: Double) -> Double {
        if t < dt { let x = t / dt; return x + x - x * x - 1 }
        if t > 1 - dt { let x = (t - 1) / dt; return x * x + x + x + 1 }
        return 0
    }
    private mutating func step(_ hz: Double) -> (Double, Double) {
        let q = p, dt = min(hz / rate, 0.45)
        p += dt; if p >= 1 { p -= 1 }
        return (q, dt)
    }
    mutating func sine(_ hz: Double, _ bend: Double = 0) -> Double { let (q, _) = step(hz); return sin(2 * .pi * q + bend) }
    mutating func saw(_ hz: Double) -> Double { let (q, dt) = step(hz); return 2 * q - 1 - Self.edge(q, dt) }
    mutating func square(_ hz: Double, _ width: Double = 0.5) -> Double {
        let (q, dt) = step(hz)
        let half = (q + 1 - width).truncatingRemainder(dividingBy: 1)
        return (q < width ? 1 : -1) + Self.edge(q, dt) - Self.edge(half, dt) - (2 * width - 1)
    }
    mutating func triangle(_ hz: Double) -> Double { let (q, _) = step(hz); return 4 * abs(q - 0.5) - 1 }
}

/// Low, band and high pass in one. Resonance 0-1.
struct Filter {
    private var a = 0.0, b = 0.0
    let rate: Double
    init(_ rate: Double) { self.rate = rate }
    mutating func run(_ x: Double, _ hz: Double, _ resonance: Double = 0) -> (low: Double, band: Double, high: Double) {
        let g = tan(.pi * min(max(hz, 10), rate * 0.45) / rate), k = 2 - 2 * min(resonance, 0.97)
        let a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2
        let v3 = x - b, v1 = a1 * a + a2 * v3, v2 = b + a2 * a + a3 * v3
        a = 2 * v1 - a; b = 2 * v2 - b
        return (v2, v1, x - k * v1 - v2)
    }
}

/// Fades from 1; before its start it stays at 1.
private func fall(_ t: Double, _ speed: Double) -> Double { exp(-max(0, t) * speed) }
private func rise(_ t: Double, _ seconds: Double) -> Double { min(1, max(0, t / seconds)) }
private let minor = [0, 3, 5, 7, 10], major = [0, 2, 4, 7, 9]        // five-note scales: nothing in them clashes
private func scale(_ steps: [Int], _ root: Int, _ n: Int) -> Int { root + steps[n % 5] + 12 * (n / 5) }

extension Kit {
    static func named(_ id: String) -> Kit { all.first { $0.id == id } ?? all[0] }

    static let all: [Kit] = [neon, chords, keys, organ, bells, marimba, harp, steel, flute, choir, strings, space, guitar, acid, tr808, club, taiko, lofi, arcade, scifi]

    // MARK: Notes

    static let neon = Kit(id: "neon", name: "Neon", symbol: "waveform", hues: (0.50, 0.92), labels: (0..<16).map { note(scale(minor, 45, $0)) },
                          release: 0.35, reverb: 20, echo: 22, echoTime: 0.27) { n, s in
        let f = Synth.hz(Double(scale(minor, 45, n)))
        let cents = [-13.0, -6, 0, 7, 12]
        var a = cents.indices.map { Osc(s.rate, Double($0) * 0.19) }, b = cents.indices.map { Osc(s.rate, Double($0) * 0.31 + 0.1) }
        let up = cents.map { f * pow(2, $0 / 1200) }, down = cents.map { f * pow(2, -$0 / 1200) }
        var sub = Osc(s.rate), fl = Filter(s.rate), fr = Filter(s.rate)
        return s.sound(2.4) { t in
            var l = 0.0, r = 0.0
            for i in 0..<5 { l += a[i].saw(up[i]); r += b[i].saw(down[i]) }
            let cut = f * 1.6 + 7500 * fall(t, 6.5) + 500, amp = rise(t, 0.003) * fall(t, 1.9), low = sub.sine(f / 2) * 1.3
            return ((fl.run(l + low, cut, 0.35).low) * amp, (fr.run(r + low, cut, 0.35).low) * amp)
        }
    }

    private static let voicings: [(String, [Int])] = [
        ("Am9", [45, 52, 55, 59, 60]), ("Fmaj7", [41, 48, 53, 57, 64]), ("Cadd9", [48, 55, 60, 62, 64]), ("G6", [43, 50, 55, 59, 64]),
        ("Em7", [40, 47, 55, 62, 64]), ("Dm9", [38, 45, 53, 60, 64]), ("G/B", [47, 50, 55, 62, 67]), ("Fmaj9", [41, 48, 57, 60, 67]),
        ("Am7", [57, 60, 64, 67, 72]), ("F/A", [57, 60, 65, 69, 72]), ("C/G", [55, 60, 64, 67, 76]), ("Gsus4", [55, 60, 62, 67, 74]),
        ("Em/G", [55, 59, 64, 71, 76]), ("Dm7", [53, 60, 62, 69, 77]), ("E7", [52, 56, 62, 68, 71]), ("Cmaj9", [60, 64, 67, 71, 74]),
    ]
    static let chords = Kit(id: "chords", name: "Chords", symbol: "pianokeys", hues: (0.72, 1.05), labels: voicings.map(\.0),
                            release: 0.5, reverb: 28, echo: 10, echoTime: 0.36) { n, s in
        let f = voicings[n].1.map { Synth.hz(Double($0)) }
        var o = (0..<(f.count * 4)).map { Osc(s.rate, Double($0) * 0.137) }, fl = Filter(s.rate), fr = Filter(s.rate), sub = Osc(s.rate)
        return s.sound(3.6) { t in
            var l = 0.0, r = 0.0
            for (i, hz) in f.enumerated() {
                l += o[i * 4].saw(hz * 1.0045) + o[i * 4 + 1].saw(hz * 0.9975)
                r += o[i * 4 + 2].saw(hz * 0.9955) + o[i * 4 + 3].saw(hz * 1.0025)
            }
            let cut = 420 + 3200 * rise(t, 0.05) * fall(t, 1.5) + 260 * sin(t * 4), amp = rise(t, 0.012) * fall(t, 0.85)
            let low = sub.sine(f[0]) * 2.2
            return ((fl.run(l, cut, 0.15).low + low) * amp, (fr.run(r, cut, 0.15).low + low) * amp)
        }
    }

    static let keys = Kit(id: "keys", name: "Keys", symbol: "music.quarternote.3", hues: (0.05, 0.16), labels: (0..<16).map { note(scale(major, 48, $0)) },
                          release: 0.25, reverb: 22, echo: 8, echoTime: 0.33) { n, s in
        let f = Synth.hz(Double(scale(major, 48, n))), bright = 1 - Double(n) / 26
        var c = Osc(s.rate), m = Osc(s.rate), c2 = Osc(s.rate), tine = Osc(s.rate)
        return s.sound(3.0) { t in
            let body = c.sine(f, m.sine(f) * (0.35 + 1.7 * fall(t, 3.2)) * bright) + 0.35 * c2.sine(f * 2.003) * fall(t, 2.5)
            let ping = tine.sine(f * 13.9) * 0.16 * fall(t, 17) * bright
            let v = (body + ping) * rise(t, 0.002) * fall(t, 1.35), sway = 0.16 * sin(2 * .pi * 4.6 * t)
            return (v * (1 + sway), v * (1 - sway))
        }
    }

    static let bells = Kit(id: "bells", name: "Bells", symbol: "bell.fill", hues: (0.45, 0.62), labels: (0..<16).map { note(scale(major, 60, $0)) },
                           release: 1.2, reverb: 42, echo: 16, echoTime: 0.41) { n, s in
        let f = Synth.hz(Double(scale(major, 60, n)))
        var a = Osc(s.rate), am = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), d = Osc(s.rate)
        return s.sound(3.8) { t in
            let main = a.sine(f, am.sine(f * 3.5) * 1.5 * fall(t, 4.5)) * fall(t, 1.1)
            let l = main + 0.32 * b.sine(f * 2.76) * fall(t, 2.6) + 0.12 * c.sine(f * 5.4) * fall(t, 5.5)
            let r = main + 0.32 * d.sine(f * 2.752) * fall(t, 2.4) - 0.10 * sin(2 * .pi * f * 5.41 * t) * fall(t, 5.0)
            let on = rise(t, 0.0015)
            return (l * on, r * on)
        }
    }

    static let marimba = Kit(id: "marimba", name: "Marimba", symbol: "xmark.triangle.circle.square.fill", hues: (0.02, 0.11), labels: (0..<16).map { note(scale(minor, 57, $0)) },
                             reverb: 20) { n, s in
        let f = Synth.hz(Double(scale(minor, 57, n)))
        var a = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), knock = Filter(s.rate)
        let ring = 4.2 + Double(n) * 0.22, side = 0.12 * Double(n % 4) - 0.18
        return s.sound(1.6) { t in
            let bar = a.sine(f) * fall(t, ring) + 0.36 * b.sine(f * 3.93) * fall(t, 17) + 0.14 * c.sine(f * 9.3) * fall(t, 44)
            let mallet = knock.run(s.noise(), 950, 0.4).band * 0.7 * fall(t, 95)
            let v = (bar + mallet) * rise(t, 0.001)
            return (v * (1 - side), v * (1 + side))
        }
    }

    static let harp = Kit(id: "harp", name: "Harp", symbol: "leaf.fill", hues: (0.24, 0.42), labels: (0..<16).map { note(scale(major, 50, $0)) },
                          release: 0.9, reverb: 32, echo: 10, echoTime: 0.3) { n, s in
        let f = Synth.hz(Double(scale(major, 50, n)))
        // A plucked string: a burst of noise going round a loop that softens it a little each time.
        func string(_ detune: Double) -> [Double] {
            let period = s.rate / (f * detune) - 0.5, size = Int(period), part = period - Double(size)
            var loop = [Double](repeating: 0, count: size), lp = Filter(s.rate), out = [Double](), at = 0, last = 0.0, held = 0.0
            for i in loop.indices { loop[i] = lp.run(s.noise(), min(9000, f * 9)).low }
            let middle = loop.reduce(0, +) / Double(size), keep = pow(0.001, 1 / (f * 4.2))
            for i in loop.indices { loop[i] -= middle }
            for _ in 0..<Int(3.2 * s.rate) {
                let x = loop[at], soft = 0.5 * (x + last) * keep
                loop[at] = soft + (held - soft) * part          // the part of a sample that keeps it in tune
                last = x; held = soft; at = at + 1 == size ? 0 : at + 1
                out.append(x)
            }
            return out
        }
        let a = string(1), b = string(1.0012)
        return s.sound(3.2) { t in
            let i = min(Int(t * s.rate), a.count - 1), on = rise(t, 0.001)
            return ((a[i] * 0.8 + b[i] * 0.35) * on, (b[i] * 0.8 + a[i] * 0.35) * on)
        }
    }

    static let organ = Kit(id: "organ", name: "Organ", symbol: "pianokeys.inverse", hues: (0.02, 0.13), labels: (0..<16).map { note(scale(major, 48, $0)) },
                           release: 0.09, reverb: 26) { n, s in
        // Each pipe is a plain tone; how loud each one is makes the organ's sound.
        let f = Synth.hz(Double(scale(major, 48, n))), pipes = [(0.5, 0.7), (1.0, 1.0), (1.5, 0.5), (2.0, 0.6), (3.0, 0.3), (4.0, 0.3), (6.0, 0.12), (8.0, 0.13)]
        var o = pipes.indices.map { Osc(s.rate, Double($0) * 0.37) }, click = Filter(s.rate)
        return s.sound(8) { t in
            // The speaker spins, so pitch and loudness swing from side to side.
            let turn = 2 * .pi * 6.1 * t, bend = 1 + 0.0028 * sin(turn)
            var x = 0.0
            for (i, p) in pipes.enumerated() { x += o[i].sine(f * p.0 * bend) * p.1 }
            let v = tanh(x * 0.5) * rise(t, 0.004) * fall(t - 6, 1.6) + click.run(s.noise(), 2600, 0.3).band * 0.2 * fall(t, 160)
            return (v * (1 + 0.28 * sin(turn)), v * (1 - 0.28 * sin(turn)))
        }
    }

    static let strings = Kit(id: "strings", name: "Strings", symbol: "theatermasks.fill", hues: (0.96, 1.12), labels: (0..<16).map { note(scale(minor, 45, $0)) },
                             release: 0.45, reverb: 40) { n, s in
        let f = Synth.hz(Double(scale(minor, 45, n))), players = [-9.0, -4, 3, 8].map { pow(2, $0 / 1200) }
        var l = players.indices.map { Osc(s.rate, Double($0) * 0.23) }, r = players.indices.map { Osc(s.rate, Double($0) * 0.41 + 0.1) }, middle = Osc(s.rate, 0.6)
        var sl = Filter(s.rate), sr = Filter(s.rate), wood = Filter(s.rate), woodR = Filter(s.rate)
        return s.sound(7) { t in
            let solo = middle.saw(f)
            var a = solo * 1.6, b = solo * 1.6
            for (i, p) in players.enumerated() {          // nobody's hand shakes at quite the same speed
                let sway = 1 + 0.004 * sin(2 * .pi * (5.1 + Double(i) * 0.23) * t + Double(i) * 1.9) * rise(t - 0.2, 0.6)
                a += l[i].saw(f * p * sway); b += r[i].saw(f / p * sway)
            }
            // The bow bites, then the tone opens up. The wooden body adds warmth.
            let cut = 600 + f * 2.6 + 900 * rise(t, 0.35), e = rise(t, 0.08) * fall(t - 4, 0.9)
            let x = sl.run(a, cut, 0.1).low, y = sr.run(b, cut, 0.1).low
            return ((x + 0.5 * wood.run(x, 450, 0.3).band) * e, (y + 0.5 * woodR.run(y, 470, 0.3).band) * e)
        }
    }

    static let flute = Kit(id: "flute", name: "Flute", symbol: "wind", hues: (0.36, 0.56), labels: (0..<16).map { note(scale(major, 60, $0)) },
                           release: 0.14, reverb: 34, echo: 10, echoTime: 0.34) { n, s in
        let f = Synth.hz(Double(scale(major, 60, n)))
        var a = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), air = Filter(s.rate), airR = Filter(s.rate), puff = Filter(s.rate)
        return s.sound(5) { t in
            let sway = sin(2 * .pi * 5.2 * t) * rise(t - 0.25, 0.5), hz = f * (1 + 0.004 * sway) * (1 - 0.018 * fall(t, 30))
            let tone = a.sine(hz) + 0.24 * b.sine(hz * 2) + 0.09 * c.sine(hz * 3)
            let e = rise(t, 0.04) * (1 + 0.1 * sway) * fall(t - 3.2, 1.6), start = puff.run(s.noise(), 2400, 0.2).band * 0.45 * fall(t, 45) * rise(t, 0.003)
            // Breath, tuned to the note: a little different on each side.
            return ((tone + air.run(s.noise(), hz * 2, 0.7).band * 0.1) * e + start, (tone + airR.run(s.noise(), hz * 2, 0.7).band * 0.1) * e + start)
        }
    }

    static let space = Kit(id: "space", name: "Space", symbol: "moon.stars.fill", hues: (0.60, 0.84), labels: (0..<16).map { note(scale(minor, 45, $0)) },
                           release: 1.8, reverb: 55, echo: 24, echoTime: 0.48) { n, s in
        let f = Synth.hz(Double(scale(minor, 45, n)))
        var o = (0..<8).map { Osc(s.rate, Double($0) * 0.123) }, fl = Filter(s.rate), fr = Filter(s.rate)
        return s.sound(9.0) { t in
            let drift = 1 + 0.0022 * sin(t * 1.9 + Double(n))
            let middle = o[0].saw(f * drift) + 0.8 * o[2].triangle(f / 2)
            let l = middle + 0.8 * o[1].saw(f * 0.9968), r = middle + 0.8 * o[4].saw(f * 1.0032)
            let glow = 0.5 * rise(t, 1.6) * (0.6 + 0.4 * sin(t * 2.7))
            let cut = 250 + f * 1.5 + 1300 * rise(t, 1.8) * (1 + 0.45 * sin(t * 0.8 + Double(n) * 0.7)), amp = rise(t, 0.07) * fall(t - 3, 0.35)
            return ((fl.run(l, cut, 0.3).low + glow * o[6].sine(f * 4.01)) * amp, (fr.run(r, cut, 0.3).low + glow * o[7].sine(f * 3.99)) * amp)
        }
    }

    static let acid = Kit(id: "acid", name: "Acid", symbol: "waveform.path.ecg", hues: (0.18, 0.36),
                          labels: ["A", "C", "D", "E", "Slide A", "Slide C", "Slide D", "Slide E", "Wob A", "Wob C", "Wob D", "Wob E", "Fast A", "Fast C", "Fast D", "Fast E"],
                          release: 0.08, reverb: 8, echo: 12, echoTime: 0.19) { n, s in
        let f = Synth.hz(Double([33, 36, 38, 40][n % 4] + (n >= 12 ? 12 : 0))), row = n / 4
        var o = Osc(s.rate), o2 = Osc(s.rate, 0.4), sub = Osc(s.rate), flt = Filter(s.rate), flt2 = Filter(s.rate)
        let wobble = [0, 0, 2 * .pi * 5.0, 2 * .pi * 10.0][row]
        return s.sound([0.7, 0.9, 2.2, 2.2][row]) { t in
            let hz = row == 1 ? f * (0.5 + 0.5 * rise(t, 0.12)) * (t > 0.3 ? 1 + rise(t - 0.3, 0.1) : 1) : f
            let raw = o.saw(hz) + (row >= 2 ? o2.square(hz * 1.006) * 0.7 : 0)
            let cut = row < 2 ? 140 + 3600 * fall(t, 7.5) : 180 + 2600 * pow(0.5 - 0.5 * cos(wobble * t), 2)
            let once = flt.run(raw, cut, 0.86).low, twice = flt2.run(once, cut * 1.5, 0.3).low
            let amp = rise(t, 0.002) * (row < 2 ? fall(t, 3.6) : fall(t - 1.4, 3))
            let v = tanh((twice * 1.7 + sub.sine(hz) * 0.8) * 1.4) * amp
            return (v, v)
        }
    }

    static let steel = Kit(id: "steel", name: "Steel Drum", symbol: "sun.max.fill", hues: (0.11, 0.50), labels: (0..<16).map { note(scale(major, 55, $0)) },
                           reverb: 24, echo: 6, echoTime: 0.25) { n, s in
        let f = Synth.hz(Double(scale(major, 55, n)))
        var a = Osc(s.rate), am = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), d = Osc(s.rate), tap = Filter(s.rate)
        return s.sound(1.9) { t in
            // The octave and the twelfth ring up a moment after the hit, which is what makes it sound like steel.
            let bend = 1 + 0.012 * fall(t, 26)
            let first = a.sine(f * bend, am.sine(f * 2) * 0.9 * fall(t, 9)) * fall(t, 3.4)
            let octave = rise(t, 0.018) * 0.62 * fall(t, 4.4), twelfth = rise(t, 0.03) * 0.3 * fall(t, 6.5)
            let hit = tap.run(s.noise(), 2300, 0.4).band * 0.35 * fall(t, 130)
            let l = first + b.sine(f * 2.004) * octave + d.sine(f * 3.01) * twelfth + hit
            let r = first + b.sine(0, 0.9) * octave + c.sine(f * 2.99) * twelfth + hit
            return (l * rise(t, 0.0012), r * rise(t, 0.0012))
        }
    }

    static let choir = Kit(id: "choir", name: "Choir", symbol: "music.mic", hues: (0.08, -0.12), labels: (0..<16).map { note(scale(major, 48, $0)) },
                           release: 0.7, reverb: 48, echo: 8, echoTime: 0.4) { n, s in
        let f = Synth.hz(Double(scale(major, 48, n)))
        // Voices are buzzes shaped by the mouth: these are the resonances of a sung "ah", a little higher for high notes.
        let up = 1 + Double(n) * 0.012, mouth = [(730.0, 1.0), (1090, 0.62), (2440, 0.30), (3400, 0.14)].map { ($0.0 * up, $0.1) }
        var airL = Filter(s.rate), airR = Filter(s.rate), v = (0..<6).map { Osc(s.rate, Double($0) * 0.29) }, fl = mouth.map { _ in Filter(s.rate) }, fr = mouth.map { _ in Filter(s.rate) }, chest = Osc(s.rate)
        return s.sound(6.0) { t in
            var l = 0.0, r = 0.0
            for i in 0..<3 {
                let wobble = 1 + 0.0065 * sin(2 * .pi * (4.9 + Double(i) * 0.37) * t + Double(i) * 2) * rise(t - 0.15, 0.5), off = [0.9965, 1, 1.0042][i]
                l += v[i].saw(f * off * wobble); r += v[i + 3].saw(f * (2 - off) * wobble)
            }
            var a = 0.0, b = 0.0
            for (i, m) in mouth.enumerated() { a += fl[i].run(l, m.0, 0.90).band * m.1; b += fr[i].run(r, m.0 * 1.01, 0.90).band * m.1 }
            let warm = chest.sine(f) * 0.35, e = rise(t, 0.11) * fall(t - 2.5, 0.8)
            return ((airL.run(a, 4800).low * 0.35 + warm) * e, (airR.run(b, 4800).low * 0.35 + warm) * e)
        }
    }

    static let guitar = Kit(id: "guitar", name: "Guitar", symbol: "guitars.fill", hues: (-0.02, 0.14),
                            labels: ["E", "G", "A", "B", "D", "E", "G", "A"] + (0..<8).map { note(scale([0, 3, 5, 7, 10], 64, $0)) },
                            release: 0.12, reverb: 16, echo: 13, echoTime: 0.32) { n, s in
        let chord = n < 8, root = chord ? scale([0, 3, 5, 7, 10], 40, n) : scale([0, 3, 5, 7, 10], 64, n - 8)
        let long = 3.0, count = Int(long * s.rate)
        // Plucked strings through a hot amplifier: root, fifth and octave for the low eight keys, one string for the rest.
        func string(_ hz: Double) -> [Double] {
            let period = s.rate / hz - 0.5, size = Int(period), part = period - Double(size)
            var loop = [Double](repeating: 0, count: size), lp = Filter(s.rate), at = 0, last = 0.0, held = 0.0, out = [Double](repeating: 0, count: count)
            for i in loop.indices { loop[i] = lp.run(s.noise(), min(7000, hz * 14)).low }
            let pick = max(1, size / 7), raw = loop, keep = pow(0.001, 1 / (hz * 6))
            for i in loop.indices { loop[i] = raw[i] - raw[(i + size - pick) % size] }      // picked near the bridge
            for i in 0..<count {
                let x = loop[at], soft = 0.5 * (x + last) * keep
                loop[at] = soft + (held - soft) * part
                last = x; held = soft; at = at + 1 == size ? 0 : at + 1
                out[i] = x
            }
            return out
        }
        let f = Synth.hz(Double(root)), strings = (chord ? [f, f * 1.4983, f * 2.001] : [f, f * 1.0025]).map(string)
        var tight = Filter(s.rate), box = Filter(s.rate), box2 = Filter(s.rate), body = Filter(s.rate)
        return s.sound(long) { t in
            let i = min(Int(t * s.rate), count - 1)
            let x = strings.reduce(0) { $0 + $1[i] }, boost = 5 + 16 * rise(t, 0.4)          // the amp evens the note out as it dies away
            let hot = tanh(tight.run(x, 95).high * boost + 0.12)
            let out = box2.run(box.run(hot, 4300, 0.25).low, 4900, 0).low, warm = out + 0.5 * body.run(out, 420, 0.3).band
            let e = rise(t, 0.002) * fall(t - 1.2, 1.8)
            return (warm * e, warm * e)
        }
    }

    // MARK: Drums

    private static func kick(_ s: Synth, low: Double, drop: Double, bend: Double, decay: Double, click: Double, length: Double) -> Sound {
        var o = Osc(s.rate), hp = Filter(s.rate)
        return s.mono(length) { t in
            let body = tanh(o.sine(low + drop * fall(t, bend)) * 1.7) * fall(t, decay)
            return (body + hp.run(s.noise(), 2600).high * click * fall(t, 220)) * rise(t, 0.0008)
        }
    }
    private static func snare(_ s: Synth, tone: Double, body: Double, wires: Double, length: Double) -> Sound {
        var a = Osc(s.rate), b = Osc(s.rate), hl = Filter(s.rate), hr = Filter(s.rate)
        return s.sound(length) { t in
            let drum = (a.sine(tone * (1 + 0.5 * fall(t, 60))) + 0.6 * b.sine(tone * 1.78)) * fall(t, 19) * body
            let l = hl.run(s.noise(), 1500).high * fall(t, wires), r = hr.run(s.noise(), 1500).high * fall(t, wires)
            return (drum + l * 0.7, drum + r * 0.7)
        }
    }
    private static func clap(_ s: Synth, tail: Double) -> Sound {
        var fl = Filter(s.rate), fr = Filter(s.rate)
        return s.sound(0.6) { t in
            var e = 0.0
            for k in 0..<3 { let u = t - Double(k) * 0.0115; e += u > 0 ? fall(u, 190) * rise(u, 0.0008) : 0 }
            e += t > 0.03 ? 0.75 * fall(t - 0.03, tail) : 0
            return (fl.run(s.noise(), 1350, 0.45).band * e, fr.run(s.noise(), 1450, 0.45).band * e)
        }
    }
    /// Hi-hats and cymbals: a cluster of clashing square waves, with only the top kept.
    private static func metal(_ s: Synth, _ decay: Double, _ length: Double, cut: Double = 7200, pitch: Double = 1, hiss: Double = 0.35, bell: Double = 0) -> Sound {
        let f = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0].map { $0 * 1.62 * pitch }
        var o = f.indices.map { Osc(s.rate, Double($0) * 0.17) }, a = Filter(s.rate), b = Filter(s.rate), c = Filter(s.rate), c2 = Filter(s.rate), ding = Osc(s.rate)
        return s.sound(length) { t in
            var x = 0.0
            for i in f.indices { x += o[i].square(f[i]) }
            let tin = b.run(a.run(x / 2.4, cut, 0.2).high, cut, 0).high
            let left = c.run(s.noise(), cut * 0.8).high * hiss, right = c2.run(s.noise(), cut * 0.8).high * hiss
            let e = fall(t, decay) * rise(t, 0.0006), d = ding.sine(3150 * pitch) * bell * fall(t, 6)
            return ((tin + left + d) * e, (tin + right + d) * e)
        }
    }
    private static func tom(_ s: Synth, _ hz: Double, skin: Double = 0.1, decay: Double = 6.5, length: Double = 0.8) -> Sound {
        var o = Osc(s.rate), lp = Filter(s.rate)
        return s.mono(length) { t in
            (o.sine(hz * (1 + 0.55 * fall(t, 22))) * fall(t, decay) + lp.run(s.noise(), 1800, 0.2).band * skin * 3 * fall(t, 45)) * rise(t, 0.001)
        }
    }
    private static func cowbell(_ s: Synth) -> Sound {
        var a = Osc(s.rate), b = Osc(s.rate, 0.3), f = Filter(s.rate)
        return s.mono(0.6) { t in f.run(a.square(562) + b.square(845), 1150, 0.35).band * (0.6 * fall(t, 38) + 0.4 * fall(t, 8)) }
    }
    private static func rim(_ s: Synth) -> Sound {
        var a = Osc(s.rate), b = Osc(s.rate)
        return s.mono(0.12) { t in tanh((a.sine(1720) * 0.8 + b.sine(470)) * 2.2) * fall(t, 75) }
    }

    static let tr808 = Kit(id: "808", name: "808", symbol: "circle.hexagongrid.fill", hues: (0.94, 1.12),
                           labels: ["Boom", "Kick", "Snare", "Clap", "Hat", "Open", "Cowbell", "Rim", "Low Tom", "Mid Tom", "High Tom", "Crash", "Sub A", "Sub C", "Sub D", "Sub E"], reverb: 7) { n, s in
        switch n {
        case 0: return kick(s, low: 46, drop: 115, bend: 34, decay: 3.0, click: 0.25, length: 1.3)
        case 1: return kick(s, low: 54, drop: 210, bend: 46, decay: 8.5, click: 0.5, length: 0.5)
        case 2: return snare(s, tone: 182, body: 0.9, wires: 15, length: 0.45)
        case 3: return clap(s, tail: 13)
        case 4: return metal(s, 58, 0.14)
        case 5: return metal(s, 7.5, 0.7)
        case 6: return cowbell(s)
        case 7: return rim(s)
        case 8, 9, 10: return tom(s, [84, 124, 176][n - 8])
        case 11: return metal(s, 2.4, 2.0, cut: 4600, hiss: 0.6)
        default:
            let f = Synth.hz(Double([33, 36, 38, 40][n - 12]))
            var o = Osc(s.rate)
            return s.mono(1.7) { t in tanh(o.sine(f * (1 + 0.9 * fall(t, 48))) * 2.1) * rise(t, 0.001) * fall(t, 1.5) }
        }
    }

    static let club = Kit(id: "club", name: "Club", symbol: "hifispeaker.2.fill", hues: (0.78, 1.0),
                          labels: ["Kick", "Clap", "Snare", "Stab", "Hat", "Open", "Shaker", "Ride", "Conga", "Bongo", "Tambo", "Crash", "Riser", "Drop", "Reverse", "Roll"],
                          reverb: 13) { n, s in
        switch n {
        case 0: return kick(s, low: 51, drop: 240, bend: 52, decay: 6.2, click: 0.8, length: 0.6)
        case 1: return clap(s, tail: 9)
        case 2: return snare(s, tone: 205, body: 0.8, wires: 11, length: 0.5)
        case 3:                                                                       // a short minor chord
            let f = [57, 60, 64, 69].map { Synth.hz(Double($0)) }
            var o = (0..<12).map { Osc(s.rate, Double($0) * 0.21) }, fl = Filter(s.rate), fr = Filter(s.rate)
            return s.sound(0.7) { t in
                var l = 0.0, r = 0.0
                for i in 0..<4 { let c = o[i + 8].saw(f[i]); l += c + 0.7 * o[i].saw(f[i] * 1.005); r += c + 0.7 * o[i + 4].saw(f[i] * 0.995) }
                let cut = 500 + 5200 * fall(t, 11), e = rise(t, 0.002) * fall(t, 6)
                return (fl.run(l, cut, 0.35).low * e, fr.run(r, cut, 0.35).low * e)
            }
        case 4: return metal(s, 46, 0.18, cut: 8200, pitch: 1.12)
        case 5: return metal(s, 8.5, 0.6, cut: 7800, pitch: 1.12)
        case 6:
            var f = Filter(s.rate)
            return s.mono(0.16) { t in f.run(s.noise(), 7600, 0.35).band * rise(t, 0.022) * fall(t - 0.022, 42) }
        case 7: return metal(s, 3.4, 1.4, cut: 6000, pitch: 1.3, hiss: 0.12, bell: 0.35)
        case 8: return tom(s, 205, skin: 0.22, decay: 11, length: 0.45)
        case 9: return tom(s, 345, skin: 0.26, decay: 17, length: 0.32)
        case 10:
            var f = Filter(s.rate)
            return s.mono(0.4) { t in f.run(s.noise(), 8200, 0.3).high * (0.55 + 0.45 * sin(2 * .pi * 31 * t)) * fall(t, 11) * rise(t, 0.002) }
        case 11: return metal(s, 1.9, 2.4, cut: 4200, pitch: 1.1, hiss: 0.8)
        case 12:
            var f = Filter(s.rate), o = Osc(s.rate), g = Filter(s.rate)
            return s.sound(2.0) { t in
                let k = t / 2, air = f.run(s.noise(), 300 * pow(30, k), 0.5).band, tone = g.run(o.saw(110 * pow(8, k)), 400 * pow(20, k), 0.3).low
                let e = k * k * (1 + 0.35 * sin(2 * .pi * (4 + 12 * k) * t))
                return ((air * 1.3 + tone * 0.35) * e, (air * 1.3 - tone * 0.35) * e)
            }
        case 13:
            var o = Osc(s.rate), f = Filter(s.rate)
            return s.mono(2.0) { t in tanh(o.sine(30 + 75 * fall(t, 1.9)) * 1.9) * fall(t, 1.1) * rise(t, 0.002) + f.run(s.noise(), 200 + 5200 * fall(t, 6)).low * fall(t, 4) }
        case 14:
            let c = metal(s, 3.0, 1.3, cut: 4200, pitch: 1.1, hiss: 0.8)
            return Sound(l: c.l.reversed(), r: c.r.reversed())
        default:
            var hits = Sound(l: [Float](repeating: 0, count: Int(1.25 * s.rate)), r: [Float](repeating: 0, count: Int(1.25 * s.rate)))
            var at = 0.0, gap = 0.125, level = 0.35
            while at < 1.0 {
                let one = snare(s, tone: 205, body: 0.6, wires: 24, length: 0.2), start = Int(at * s.rate)
                for i in one.l.indices where start + i < hits.l.count { hits.l[start + i] += one.l[i] * Float(level); hits.r[start + i] += one.r[i] * Float(level) }
                at += gap; gap = max(0.032, gap * 0.87); level = min(1, level + 0.06)
            }
            return hits
        }
    }

    /// A big drum's skin. It rings at these odd steps above its lowest note.
    private static func skin(_ s: Synth, _ hz: Double, decay: Double, slap: Double, length: Double) -> Sound {
        var a = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), stick = Filter(s.rate), thump = Filter(s.rate)
        return s.mono(length) { t in
            let bend = 1 + 0.28 * fall(t, 26)
            let ring = a.sine(hz * bend) * fall(t, decay) + 0.42 * b.sine(hz * 1.59 * bend) * fall(t, decay * 1.9) + 0.24 * c.sine(hz * 2.14 * bend) * fall(t, decay * 2.6)
            let hit = stick.run(s.noise(), 1100, 0.2).band * slap * fall(t, 60) + thump.run(s.noise(), 260).low * slap * fall(t, 16)
            return tanh((ring + hit) * 1.5) * rise(t, 0.001)
        }
    }
    private static func wood(_ s: Synth, _ hz: Double, _ speed: Double) -> Sound {
        var a = Osc(s.rate), b = Osc(s.rate), tick = Filter(s.rate)
        return s.mono(0.25) { t in (a.sine(hz) + 0.6 * b.sine(hz * 1.71) + tick.run(s.noise(), hz * 2, 0.3).band * fall(t, 200)) * fall(t, speed) * rise(t, 0.0008) }
    }
    private static func gong(_ s: Synth, _ seconds: Double) -> Sound {
        let tones = [92.0, 136, 194, 254, 327, 453, 611], parts = tones.enumerated().map { (hz: $1, wait: 0.02 + 0.05 * Double($0), fade: 0.55 + 0.28 * Double($0)) }
        var l = parts.indices.map { Osc(s.rate, Double($0) * 0.19) }, r = parts.indices.map { Osc(s.rate, Double($0) * 0.19 + 0.08) }, shine = Filter(s.rate)
        return s.sound(seconds) { t in
            var x = 0.0, y = 0.0
            for (i, p) in parts.enumerated() { let k = rise(t, p.wait) * fall(t, p.fade); x += l[i].sine(p.hz) * k; y += r[i].sine(p.hz * 1.002) * k }       // the high tones bloom late
            let hiss = shine.run(s.noise(), 3800, 0.2).band * 0.5 * rise(t, 0.25) * fall(t, 1.6)
            return (x + hiss, y + hiss)
        }
    }

    static let taiko = Kit(id: "taiko", name: "Taiko", symbol: "figure.taichi", hues: (-0.04, 0.09),
                           labels: ["Boom", "Deep", "Low", "Mid", "High", "Rim", "Stick", "Clack", "Gong", "Chime", "Shaker", "Roll", "Slam", "Thunder", "Swell", "Double"], reverb: 30) { n, s in
        switch n {
        case 0: return skin(s, 48, decay: 2.6, slap: 0.7, length: 1.7)
        case 1: return skin(s, 63, decay: 3.4, slap: 0.7, length: 1.3)
        case 2: return skin(s, 86, decay: 4.6, slap: 0.8, length: 1.0)
        case 3: return skin(s, 124, decay: 6.5, slap: 0.9, length: 0.8)
        case 4: return skin(s, 196, decay: 9, slap: 1.0, length: 0.55)
        case 5: return wood(s, 640, 34)
        case 6: return wood(s, 1180, 42)
        case 7: return wood(s, 1750, 55)
        case 8: return gong(s, 5)
        case 9: return metal(s, 5, 1.1, cut: 3000, pitch: 1.2, hiss: 0.05, bell: 1.4)
        case 10:
            var f = Filter(s.rate)
            return s.mono(0.2) { t in f.run(s.noise(), 6200, 0.35).band * rise(t, 0.03) * fall(t - 0.03, 34) }
        case 13:
            var f = Filter(s.rate), g = Filter(s.rate), slow = Filter(s.rate)
            return s.sound(3.2) { t in
                let rumble = 0.55 + 2.4 * abs(slow.run(s.noise(), 7).low), cut = 90 + 900 * fall(t, 5), e = rise(t, 0.01) * fall(t, 1.1) * rumble
                return (f.run(s.noise(), cut, 0.2).low * e, g.run(s.noise(), cut, 0.2).low * e)
            }
        case 14:
            let g = gong(s, 1.8)
            return Sound(l: g.l.reversed(), r: g.r.reversed())
        default:                                           // several hits: a roll that speeds up, a slam, a double
            var hits: [(at: Double, hz: Double, level: Double)] = []
            switch n {
            case 11: for i in 0..<14 { let k = Double(i); hits.append((1.15 * (1 - pow(1 - k / 14, 1.5)), 96, 0.4 + 0.045 * k)) }
            case 12: hits = [(0, 48, 1), (0.012, 86, 0.9), (0.02, 640, 0.4)]
            default: hits = [(0, 86, 0.8), (0.13, 63, 1)]
            }
            let count = Int(1.9 * s.rate)
            var out = Sound(l: [Float](repeating: 0, count: count), r: [Float](repeating: 0, count: count))
            for h in hits {
                let one = h.hz > 500 ? wood(s, h.hz, 34) : skin(s, h.hz, decay: 300 / h.hz, slap: 0.8, length: 0.9), start = Int(h.at * s.rate)
                for i in one.l.indices where start + i < count { out.l[start + i] += one.l[i] * Float(h.level); out.r[start + i] += one.r[i] * Float(h.level) }
            }
            return out
        }
    }

    /// Lo-fi: dusty drums, a jazzy chord row, bass to match, and a few notes on top. Everything fits together.
    static let lofi = Kit(id: "lofi", name: "Lo-Fi", symbol: "headphones", hues: (0.58, 0.98),
                          labels: ["Kick", "Snare", "Hat", "Vinyl", "Dm9", "G13", "Cmaj9", "Am9", "Bass D", "Bass G", "Bass C", "Bass A", "E5", "G5", "A5", "C6"],
                          reverb: 15, echo: 9, echoTime: 0.37) { n, s in
        func soft(_ f: [Double], _ seconds: Double, _ decay: Double) -> Sound {
            var o = f.map { _ in Osc(s.rate) }, m = f.map { _ in Osc(s.rate) }, lp = Filter(s.rate), hiss = Filter(s.rate)
            return s.sound(seconds) { t in
                let wow = 1 + 0.0035 * sin(2 * .pi * 0.9 * t + Double(n)) + 0.0012 * sin(2 * .pi * 6.3 * t)        // a tired tape player
                var x = 0.0
                for i in f.indices { x += o[i].sine(f[i] * wow, m[i].sine(f[i] * wow) * (0.3 + 1.3 * fall(t, 3.5))) }
                let v = lp.run(tanh(x / Double(f.count) * 1.6), 1900, 0.1).low * fall(t, decay) * rise(t, 0.006) + hiss.run(s.noise(), 4000).band * 0.006
                return (v * (1 + 0.1 * sin(t * 5)), v * (1 - 0.1 * sin(t * 5)))
            }
        }
        func hz(_ notes: [Int]) -> [Double] { notes.map { Synth.hz(Double($0)) } }
        switch n {
        case 0: return kick(s, low: 57, drop: 95, bend: 38, decay: 9, click: 0.18, length: 0.45)
        case 1:
            var lp = Filter(s.rate), body = Osc(s.rate), crack = Filter(s.rate)
            return s.mono(0.4) { t in
                let raw = body.sine(188) * 0.7 * fall(t, 24) + crack.run(s.noise(), 1700, 0.2).band * 1.4 * fall(t, 17)
                return lp.run((raw * 14).rounded() / 14, 5200, 0.1).low * rise(t, 0.001)
            }
        case 2: return metal(s, 44, 0.14, cut: 6000, pitch: 0.92, hiss: 0.3)
        case 3:
            var f = Filter(s.rate), pop = 0.0
            return s.sound(4.0) { t in
                if s.noise() > 0.99965 { pop = s.noise() * 1.4 }
                let c = f.run(pop, 3200, 0.5).band + s.noise() * 0.025
                pop *= 0.82
                let e = rise(t, 0.3) * fall(t - 3, 4)
                return (c * e, c * e * 0.8 + s.noise() * 0.012 * e)
            }
        case 4: return soft(hz([50, 57, 60, 64, 65]), 3.0, 1.1)
        case 5: return soft(hz([43, 53, 59, 64, 69]), 3.0, 1.1)
        case 6: return soft(hz([48, 55, 59, 62, 64]), 3.0, 1.1)
        case 7: return soft(hz([45, 55, 59, 60, 64]), 3.0, 1.1)
        case 8...11:
            let f = hz([[38, 43, 36, 45][n - 8]])[0]
            var o = Osc(s.rate), lp = Filter(s.rate), o2 = Osc(s.rate)
            return s.mono(1.3) { t in lp.run(tanh((o.sine(f) + 0.3 * o2.triangle(f)) * 1.8), 700, 0.1).low * rise(t, 0.004) * fall(t, 2.4) }
        default: return soft(hz([[76, 79, 81, 84][n - 12]]), 1.8, 2.2)
        }
    }

    // MARK: Games and space ships

    /// A row of beeps: (midi note, seconds).
    private static func tune(_ s: Synth, _ notes: [(Int, Double)], width: Double = 0.25, tail: Double = 0.18) -> Sound {
        var o = Osc(s.rate), i = 0, start = 0.0
        return s.mono(notes.reduce(tail) { $0 + $1.1 }) { t in
            while i < notes.count - 1, t >= start + notes[i].1 { start += notes[i].1; i += 1 }
            let last = i == notes.count - 1
            return o.square(Synth.hz(Double(notes[i].0)), width) * (last ? fall(t - start, 7) : 1 - 0.35 * (t - start) / notes[i].1)
        }
    }
    /// A tone that slides from one pitch to another.
    private static func slide(_ s: Synth, _ from: Double, _ to: Double, _ seconds: Double, square: Bool, decay: Double) -> Sound {
        var o = Osc(s.rate)
        return s.mono(seconds) { t in
            let hz = from * pow(to / from, t / seconds)
            return (square ? o.square(hz, 0.3) : o.sine(hz)) * fall(t, decay) * rise(t, 0.001)
        }
    }
    /// Old game console noise: random steps that get slower.
    private static func rumble(_ s: Synth, _ seconds: Double, from: Double, to: Double, decay: Double) -> Sound {
        var hold = 0.0, clock = 1.0
        return s.mono(seconds) { t in
            clock += from * pow(to / from, t / seconds) / s.rate
            if clock >= 1 { clock -= 1; hold = s.noise() > 0 ? 1 : -1 }
            return hold * fall(t, decay) * rise(t, 0.0008)
        }
    }

    static let arcade = Kit(id: "arcade", name: "Arcade", symbol: "gamecontroller.fill", hues: (0.33, 0.55),
                            labels: (0..<8).map { note(scale(major, 60, $0)) } + ["Coin", "Jump", "Laser", "Power Up", "Boom", "Hit", "Bonus", "Game Over"], reverb: 5, echo: 8, echoTime: 0.15) { n, s in
        switch n {
        case 0..<8:
            let f = Synth.hz(Double(scale(major, 60, n)))
            var o = Osc(s.rate), o2 = Osc(s.rate)
            return s.sound(0.75) { t in
                let hz = f * (1 + 0.006 * sin(2 * .pi * 6 * t) * rise(t - 0.12, 0.1)), e = rise(t, 0.001) * fall(t, 3.6)
                let a = o.square(hz, 0.25) * e, b = o2.square(hz * 1.004, 0.5) * e * 0.6
                return (a + b * 0.4, a * 0.6 + b)
            }
        case 8: return tune(s, [(79, 0.06), (86, 0.08)], width: 0.5, tail: 0.35)
        case 9: return slide(s, 210, 760, 0.2, square: true, decay: 3)
        case 10: return slide(s, 2100, 130, 0.28, square: true, decay: 6)
        case 11: return tune(s, [60, 64, 67, 72, 67, 72, 76, 79, 84].map { ($0, 0.052) }, tail: 0.25)
        case 12: return rumble(s, 1.0, from: 9000, to: 350, decay: 4.2)
        case 13: return rumble(s, 0.18, from: 5200, to: 900, decay: 18)
        case 14: return tune(s, [(72, 0.075), (74, 0.075), (79, 0.075), (77, 0.075), (81, 0.075), (84, 0.09)], width: 0.5, tail: 0.3)
        default: return tune(s, [(67, 0.17), (64, 0.17), (61, 0.2), (58, 0.24), (55, 0.3)], width: 0.4, tail: 0.5)
        }
    }

    static let scifi = Kit(id: "scifi", name: "Sci-Fi", symbol: "sparkles", hues: (0.40, 0.78),
                           labels: ["Laser", "Blaster", "Zap", "Blast", "Beam Up", "Warp", "Shield", "Swoosh", "Droid", "Alien", "Radar", "Saucer", "Glitch", "Alarm", "Bubble", "Shutdown"],
                           reverb: 24, echo: 20, echoTime: 0.21) { n, s in
        var a = Osc(s.rate), b = Osc(s.rate), c = Osc(s.rate), d = Osc(s.rate, 0.3), f = Filter(s.rate), g = Filter(s.rate)
        switch n {
        case 0: return s.mono(0.4) { t in (a.saw(180 + 2600 * fall(t, 11)) * 0.5 + b.sine(180 + 2600 * fall(t, 11))) * fall(t, 6) * rise(t, 0.001) }
        case 1: return s.mono(0.4) { t in tanh((a.sine(90 + 900 * fall(t, 16), b.sine(310) * 3) + f.run(s.noise(), 3000 * fall(t, 9) + 200).low) * 1.6) * fall(t, 9) }
        case 2:
            var hz = 400.0, next = 0.0
            return s.sound(0.45) { t in
                if t >= next { hz = 300 + 2600 * abs(s.noise()); next += 0.013 }
                let v = a.saw(118) * b.sine(hz) * fall(t, 5)
                return (v, v * (0.6 + 0.4 * sin(t * 90)))
            }
        case 3: return s.sound(2.0) { t in
            let sub = tanh(a.sine(34 + 60 * fall(t, 3)) * 1.8) * fall(t, 1.8), cut = 90 + 4200 * fall(t, 3.6)
            return (sub + f.run(s.noise(), cut).low * 1.5 * fall(t, 2.4), sub + g.run(s.noise(), cut).low * 1.5 * fall(t, 2.4)) }
        case 4: return s.sound(1.4) { t in
            let step = floor(t * 18), hz = 300 * pow(2, step / 12 * 1.4), e = rise(t, 0.02) * fall(t - 0.9, 5) * (0.55 + 0.45 * sin(2 * .pi * 18 * t))
            return ((a.sine(hz) + 0.4 * b.sine(hz * 2.01)) * e, (c.sine(hz * 1.5) + 0.4 * d.sine(hz * 2.99)) * e) }
        case 5: return s.sound(1.8) { t in
            let k = t / 1.8, hz = 55 * pow(2, 3.2 * k * k), e = rise(t, 0.05) * (k < 0.92 ? 1 : (1 - k) / 0.08), cut = 200 * pow(45, k)
            return (f.run(a.saw(hz) + b.saw(hz * 1.008), cut, 0.5).low * e, g.run(c.saw(hz * 0.993) + d.saw(hz * 1.004), cut, 0.5).low * e) }
        case 6: return s.sound(1.6) { t in
            let e = rise(t, 0.06) * fall(t - 0.8, 4), w = 0.5 + 0.5 * sin(2 * .pi * 7.5 * t)
            return (f.run(a.saw(110) + b.saw(110.7), 260 + 1700 * w, 0.75).band * e, g.run(c.saw(109.4), 260 + 1700 * (1 - w), 0.75).band * e * 1.6) }
        case 7: return s.sound(0.8) { t in
            let k = t / 0.8, x = f.run(s.noise(), 300 + 5200 * pow(sin(.pi * k), 2), 0.55).band * pow(sin(.pi * k), 1.5)
            return (x * (1 - k) * 1.8, x * k * 1.8) }
        case 8:
            var hz = 900.0, next = 0.0, on = 1.0
            return s.mono(0.95) { t in
                if t >= next { hz = 520 * pow(2, floor(12 * (s.noise() + 1)) / 12); next += 0.055 + 0.03 * abs(s.noise()); on = s.noise() > -0.75 ? 1 : 0 }
                return a.sine(hz * (1 + 0.05 * sin(2 * .pi * 40 * t))) * on * fall(t - 0.8, 25)
            }
        case 9: return s.sound(1.5) { t in
            let hz = 420 * (1 + 0.32 * sin(2 * .pi * 1.3 * t)) * (1 + 0.03 * sin(2 * .pi * 7 * t)), e = rise(t, 0.08) * fall(t - 1.0, 6)
            return ((a.sine(hz) + 0.25 * b.sine(hz * 2)) * e, (c.sine(hz * 1.004) + 0.25 * d.sine(hz * 2.01)) * e) }
        case 10: return s.sound(1.6) { t in
            let one = a.sine(1240, 0.8 * sin(2 * .pi * 1240 * t)) * fall(t, 5.5), two = t > 0.42 ? 0.45 * b.sine(1240) * fall(t - 0.42, 6) : 0
            return (one + two * 0.3, one * 0.5 + two) }
        case 11: return s.sound(1.8) { t in
            let e = rise(t, 0.1) * fall(t - 1.2, 5)
            return (a.sine(520 + 210 * sin(2 * .pi * 5.2 * t)) * e, b.sine(780 + 260 * sin(2 * .pi * 5.2 * t + 1.5)) * e) }
        case 12:
            var hold = 0.0, count = 0
            return s.mono(0.65) { t in
                let chunk = floor(t * 16), step = 6 + Int(chunk.truncatingRemainder(dividingBy: 5)) * 9
                count += 1
                if count % step == 0 { hold = (a.square(140 * pow(2, chunk.truncatingRemainder(dividingBy: 4)) * Double(step)) * 5).rounded() / 5 }
                return hold * (Int(chunk) % 3 == 2 ? 0 : 1) * fall(t, 1.6)
            }
        case 13: return s.mono(1.0) { t in
            let hz = Int(t * 6) % 2 == 0 ? 690.0 : 920.0
            return f.run(a.square(hz, 0.5), 2600, 0.2).low * fall(t - 0.9, 40) * rise(t, 0.004) }
        case 14: return s.sound(0.42) { t in
            let one = a.sine(380 + 5200 * t) * fall(t, 22), two = t > 0.13 ? b.sine(560 + 6800 * (t - 0.13)) * fall(t - 0.13, 24) : 0
            return (one + two * 0.35, one * 0.35 + two) }
        default: return s.sound(1.6) { t in
            let k = t / 1.6, hz = 620 * pow(0.055, k)
            return (f.run(a.saw(hz), 3800 * pow(0.05, k) + 80, 0.4).low * (1 - k), g.run(b.saw(hz * 1.01), 3800 * pow(0.05, k) + 80, 0.4).low * (1 - k)) }
        }
    }

    // MARK: Making the sounds

    /// The sounds, evened out in loudness. Takes a moment, so call it off the main thread.
    func render(rate: Double, only: [Int] = Array(0..<16)) -> [Sound] {
        var out = [Sound?](repeating: nil, count: only.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: only.count) { i in
            let n = only[i], s = Self.even(make(n, Synth(rate: rate, seed: n * 7919 + id.count)), rate)
            lock.lock(); out[i] = s; lock.unlock()
        }
        return out.map { $0! }
    }

    /// Same loudness for every sound, judged the way ears do (treble counts more, deep bass less, over its loudest 60 ms), and nothing over -1.4 dB.
    private static func even(_ s: Sound, _ rate: Double) -> Sound {
        func centred(_ x: [Float]) -> [Double] {           // removes any constant offset, gently enough to leave the bass alone
            var low = 0.0, out = [Double](); out.reserveCapacity(x.count)
            let k = 2 * .pi * 9 / rate
            for v in x { low += (Double(v) - low) * k; out.append(Double(v) - low) }
            return out
        }
        func heard(_ x: [Double]) -> [Double] {
            var shelf = Filter(rate), bass = Filter(rate)
            return x.map { bass.run($0 + 0.585 * shelf.run($0, 1500).high, 42).high }
        }
        var l = centred(s.l), r = centred(s.r)
        let n = l.count, w = max(1, min(n, Int(0.06 * rate))), tail = Int(0.012 * rate)
        for i in max(0, n - tail)..<n { let k = Double(n - 1 - i) / Double(tail); l[i] *= k; r[i] *= k }
        let a = heard(l), b = heard(r)
        var peak = 0.0, sum = 0.0, best = 0.0
        for i in 0..<n {
            peak = max(peak, abs(l[i]), abs(r[i]))
            sum += (a[i] * a[i] + b[i] * b[i]) / 2
            if i >= w { sum -= (a[i - w] * a[i - w] + b[i - w] * b[i - w]) / 2 }
            best = max(best, sum / Double(w))
        }
        guard peak > 0 else { return s }
        let g = min(0.85 / peak, 0.2 / max(sqrt(best), 1e-6))
        return Sound(l: l.map { Float($0 * g) }, r: r.map { Float($0 * g) })
    }
}
