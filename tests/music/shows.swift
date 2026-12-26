import Foundation
// The same presses as shows.py, one line per frame, to prove that the screen and the pad draw the same shows. Run by tests/test_music.sh.
let colours = (0..<16).map { RGB(r: $0 * 16, g: 255 - $0 * 15, b: ($0 * 53) % 256) }
for name in ["shockwave", "lasers", "flood", "vortex", "equalizer", "aurora", "rain", "comet", "flip", "snake"] {
    let s = LightShow(); s.set(name, colours)
    for n in 0..<240 {
        let now = 100_000 + n * 25
        if n == 4 { s.press(9, now); s.down = [9] }; if n == 14 { s.down = [] }; if n == 20 { s.press(2, now); s.down = [2] }; if n == 60 { s.down = [] }
        if n > 80 && n % 7 == 0 { s.press(n % 16, now) }; if n % 19 == 0 { s.beat() }
        s.levels = (0..<4).map { (n * (11 + $0 * 7)) % 256 }
        print(name, n, s.colours(at: now).map { "\($0.r),\($0.g),\($0.b)" }.joined(separator: " "))
    }
}
