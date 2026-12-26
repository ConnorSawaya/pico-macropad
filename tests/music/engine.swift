// Plays scripted performances through the sound engine without any speaker, and checks the result. Run by tests/test_music.sh.
import Foundation
let rate = 48_000.0
var bad = 0
func check(_ ok: Bool, _ what: String) { if !ok { bad += 1; print("  FAIL", what) } }
func slots(_ kit: Kit, _ only: [Int] = Array(0..<16)) -> [SoundCore.Slot] {
    kit.render(rate: rate, only: only).map { s in
        let l = UnsafeMutablePointer<Float>.allocate(capacity: s.l.count), r = UnsafeMutablePointer<Float>.allocate(capacity: s.r.count)
        l.initialize(from: s.l, count: s.l.count); r.initialize(from: s.r, count: s.r.count)
        return .init(l: l, r: r, count: s.l.count, release: kit.release.map { Float($0 * rate) } ?? 0)
    }
}
func setup(_ kit: Kit, _ beat: Beat = .named("off"), arp: Bool = false, tempo: Double? = nil) -> SoundCore.Setup {
    let timed = !beat.rows.isEmpty || arp, t = tempo ?? beat.tempo
    return .init(rate: rate, echo: kit.echo / 100 * 1.5, echoTime: timed ? 45 / t : kit.echoTime, room: kit.reverb / 100, beat: !beat.rows.isEmpty, arp: arp, tempo: t, swing: beat.swing)
}
func rows(_ b: Beat) -> [[UInt8]] { b.rows.map { $0.map { UInt8($0.wholeNumberValue ?? 0) } } }
/// events: (seconds, key, down)
func perform(_ core: SoundCore, _ seconds: Double, _ events: [(Double, Int, Bool)] = [], frames: Int = 256) -> (l: [Float], r: [Float], levels: [Int]) {
    var l = [Float](repeating: 0, count: Int(seconds * rate)), r = l, at = 0, todo = events.sorted { $0.0 < $1.0 }, top = [0, 0, 0, 0]
    while at + frames <= l.count {
        while let e = todo.first, e.0 * rate <= Double(at) { core.key(e.1, down: e.2, always: true); todo.removeFirst() }
        l.withUnsafeMutableBufferPointer { a in r.withUnsafeMutableBufferPointer { b in core.render(frames, a.baseAddress! + at, b.baseAddress! + at) } }
        at += frames
        let n = core.news(); for i in 0..<4 { top[i] = max(top[i], n.levels[i]) }
    }
    return (l, r, top)
}
func peak(_ x: (l: [Float], r: [Float], levels: [Int]), _ a: Double = 0, _ b: Double = 1e9) -> Float { let i = Int(a * rate), j = min(x.l.count, Int(b * rate)); return zip(x.l[i..<j], x.r[i..<j]).reduce(0) { max($0, abs($1.0), abs($1.1)) } }
func rms(_ x: (l: [Float], r: [Float], levels: [Int]), _ a: Double, _ b: Double) -> Double { let i = Int(a * rate), j = Int(b * rate); return sqrt(zip(x.l[i..<j], x.r[i..<j]).reduce(0.0) { $0 + Double($1.0 * $1.0 + $1.1 * $1.1) / 2 } / Double(j - i)) }

print("kit         1 note: heard after, loudness | mash of 8: peak, loudness | tail 4 s after letting go | levels low-high")
for kit in Kit.all {
    let c = SoundCore(); c.load(setup(kit), keys: { let s = slots(kit); return (0..<16).map { s[Kit.note(for: $0)] } }(), drums: [], rows: [])
    let one = perform(c, 6, [(0.5, 9, true), (0.9, 9, false)])
    let onset = one.l.firstIndex { abs($0) > 0.004 }.map { Double($0) / rate - 0.5 } ?? 9
    let c2 = SoundCore(); c2.load(setup(kit), keys: { let s = slots(kit); return (0..<16).map { s[Kit.note(for: $0)] } }(), drums: [], rows: [])
    var hands: [(Double, Int, Bool)] = []
    for k in 0..<8 { for n in 0..<4 { let t = 0.2 + Double(n) * 0.5; hands.append((t, k * 2, true)); hands.append((t + 0.35, k * 2, false)) } }
    let mash = perform(c2, 3, hands)
    let p = peak(mash), tail = peak(one, 5, 6)
    print(String(format: "%-10@ %6.1f ms  %.3f  |  %.2f  %.3f  |  %.4f  |  ", kit.id as NSString, onset * 1000, rms(one, 0.5, 0.75), p, rms(mash, 0.3, 2.2), tail), one.levels, mash.levels)
    check(onset < 0.03, "\(kit.id) starts late"); check(p <= 0.8901 && p > 0.3, "\(kit.id) peak \(p)"); let fine = one.l.allSatisfy { $0.isFinite } && mash.l.allSatisfy { $0.isFinite }; check(fine, "\(kit.id) not finite")
    check(tail < 0.02, "\(kit.id) keeps ringing"); check(peak(one, 0, 0.49) == 0, "\(kit.id) not silent before"); check(mash.levels.max()! > 120, "\(kit.id) levels low")

}
/// How far a sound is from the note on its label, in hundredths of a half step.
func offTune(_ s: Sound, _ label: String) -> Double? {
    let names = ["C": 0, "C♯": 1, "D": 2, "E♭": 3, "E": 4, "F": 5, "F♯": 6, "G": 7, "A♭": 8, "A": 9, "B♭": 10, "B": 11]
    guard let octave = label.last?.wholeNumberValue, let n = names[String(label.dropLast())] else { return nil }
    let from = Int(0.05 * rate), count = min(s.l.count - from, Int(rate)), note = Synth.hz(Double(n + 12 * (octave + 1)))
    var best = (0.0, 0.0)
    for cents in stride(from: -72.0, through: 72, by: 4) {          // how strongly each pitch near the note is there
        let turn = 2 * .pi * note * pow(2, cents / 1200) / rate, c = 2 * cos(turn)
        var a = 0.0, b = 0.0
        for i in 0..<count {
            let x = Double(s.l[from + i] + s.r[from + i]) * (0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(count))) + c * a - b
            b = a; a = x
        }
        let power = a * a + b * b - c * a * b
        if power > best.0 { best = (power, cents) }
    }
    return best.1
}
for kit in Kit.all where kit.id != "chords" {                          // chord names like G6 look like notes
    let off = zip(kit.render(rate: rate), kit.labels).compactMap { s, l in offTune(s, l).map { (l, $0) } }
    if let worst = off.max(by: { abs($0.1) < abs($1.1) }) {
        print(String(format: "%-8@ %2d notes, at most %2.0f cents off", kit.id as NSString, off.count, abs(worst.1)))
        check(abs(worst.1) <= 20, "\(kit.id) \(worst.0) is \(worst.1) cents off")
    }
}
print("beat       tempo  bars kept in time (ms off, worst)  peak  loudness  levels")
for b in Beat.all.dropFirst() {
    let c = SoundCore(), kit = Kit.named("keys"); c.load(setup(kit, b), keys: slots(kit), drums: slots(Kit.named(b.kit), b.sounds), rows: rows(b))
    let x = perform(c, 12)
    // the first drum of every two bars must land exactly when the tempo says
    let loop = 60 / b.tempo * 8, a = x.l
    var worst = 0.0
    // compare each loop with the first one: identical means perfectly in time
    let n = Int(0.05 * rate), first = Array(a[0..<n]); var k = 1
    while Double(k) * loop + 0.06 < 12 {
        let at = Int(Double(k) * loop * rate); var best = (Float.infinity, 0)
        for d in -240...240 { var e: Float = 0; for i in stride(from: 0, to: n, by: 4) { let v = a[at + d + i] - first[i]; e += v * v }; if e < best.0 { best = (e, d) } }
        worst = max(worst, abs(Double(best.1)) / rate * 1000); k += 1
    }
    print(String(format: "%-10@ %4.0f   %d loops, %.2f ms off    %.2f  %.3f  ", b.id as NSString, b.tempo, k - 1, worst, peak(x), rms(x, 0, 11)), x.levels)
    check(worst < 1, "\(b.id) drifts"); check(b.rows.allSatisfy { $0.count == 32 }, "\(b.id) rows are not 32 long: \(b.rows.map(\.count))"); check(b.rows.count == b.sounds.count, "\(b.id) rows/sounds")
    check(peak(x) <= 0.8901, "\(b.id) clips")
}
print("reverb and echo against the plain sound, and the peak of 1 and 3 notes:")
for kit in Kit.all {
    let sounds = slots(kit), order = (0..<16).map { sounds[Kit.note(for: $0)] }; var dry = setup(kit); dry.echo = 0; dry.room = 0; var room = setup(kit); room.echo = 0
    func play(_ s: SoundCore.Setup, _ k: [Int]) -> (l: [Float], r: [Float], levels: [Int]) { let c = SoundCore(); c.load(s, keys: order, drums: [], rows: []); return perform(c, 3, k.flatMap { [(0.1, $0, true), (0.6, $0, false)] }) }
    func power(_ x: [Float]) -> Double { x.reduce(0.0) { $0 + Double($1 * $1) } }
    // average over all 16 keys, and how unevenly the reverb treats them
    var wet: [Double] = [], echo: [Double] = []
    for k in 0..<16 { let a = play(dry, [k]), b = play(room, [k]), e = play(setup(kit), [k]), d = power(a.l) + power(a.r)
        wet.append(10 * log10((power(zip(b.l, a.l).map { $0 - $1 }) + power(zip(b.r, a.r).map { $0 - $1 })) / d)); echo.append(10 * log10(max(1e-9, power(zip(e.l, b.l).map { $0 - $1 }) + power(zip(e.r, b.r).map { $0 - $1 })) / d)) }
    let mean = wet.reduce(0, +) / 16, spread = sqrt(wet.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / 16)
    print(String(format: "  %-8@ reverb %5.1f dB (uneven by %.1f)  echo %5.1f dB   peak %.2f  %.2f", kit.id as NSString, mean, spread, echo.reduce(0, +) / 16, peak(play(setup(kit), [9])), peak(play(setup(kit), [8, 9, 10]))))
}
do { // arpeggio: three held keys, one after another, in time
    let c = SoundCore(), kit = Kit.named("marimba"); c.load(setup(kit, arp: true, tempo: 120), keys: slots(kit), drums: [], rows: [])
    var hits: [Int] = [], at = 0; var l = [Float](repeating: 0, count: 256), r = l
    for (k, d) in [(3, true), (7, true), (1, true)] { c.key(k, down: d, always: true) }
    while at < Int(2.0 * rate) { c.render(256, &l, &r); hits += c.news().hits; at += 256 }
    for k in [3, 7, 1] { c.key(k, down: false, always: true) }; for _ in 0..<200 { c.render(256, &l, &r) }; let after = c.news().hits
    print("arpeggio:", hits, "then after letting go:", after); check(hits.count == 7 && Set(hits) == [1, 3, 7] && after.isEmpty, "arpeggio")
}
do { // how much work it is: everything at once
    let c = SoundCore(), kit = Kit.named("space"), b = Beat.named("house"); c.load(setup(kit, b, arp: true), keys: slots(kit), drums: slots(Kit.named(b.kit), b.sounds), rows: rows(b))
    let t = Date(); _ = perform(c, 10, (0..<16).map { (0.1, $0, true) }); let used = Date().timeIntervalSince(t) / 10 * 100
    print(String(format: "work: %.1f%% of one processor core with 16 keys held, a beat and an arpeggio", used)); check(used < 15, "too much work")
}
print(bad == 0 ? "all sound checks passed" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
