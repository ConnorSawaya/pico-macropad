// Writes every sound the Mac app makes to a folder, to compare with the web app's. Run by tests/test_music.sh.
import Foundation
for k in Kit.all {
    for (i, s) in k.render(rate: 48_000).enumerated() {
        var both = [Float](); both.reserveCapacity(s.l.count * 2)
        for j in s.l.indices { both.append(s.l[j]); both.append(s.r[j]) }
        try! both.withUnsafeBufferPointer { Data(buffer: $0) }.write(to: URL(fileURLWithPath: "\(CommandLine.arguments[1])/\(k.id)-\(String(format: "%02d", i)).f32"))
    }
}
