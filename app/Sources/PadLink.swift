import Foundation
import IOKit
import IOKit.serial

/// USB serial link to the pad. Only ever opens a port that belongs to a CircuitPython Pico.
final class PadLink {
    private let queue = DispatchQueue(label: "pad.link", qos: .userInteractive)
    private var fd: Int32 = -1
    private var source: DispatchSourceRead?
    private var timer: DispatchSourceTimer?
    private var buffer = Data()
    private var outbox = Data()
    /// Both are called on the main thread.
    var onLine: (String, String) -> Void = { _, _ in }
    /// Keys, the moment they arrive and on this link's own thread, so sounds don't wait for the screen.
    var onKey: (Int, Bool) -> Void = { _, _ in }
    /// Connected or not, and the board's own ID (its USB serial number).
    var onConnect: (Bool, String) -> Void = { _, _ in }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 1)
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
    }

    func send(_ object: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: object) else { return }
        queue.async { self.outbox.append(d + Data([10])); self.flush() }
    }

    /// Ends whatever half a line may be on its way, so the next message starts clean.
    func newLine() { queue.async { self.outbox.append(10); self.flush() } }

    /// Closes the port; it opens again within a second.
    func reconnect() { queue.async { self.drop() } }

    private func tick() {
        if fd < 0, let p = Self.findPort() { open(p.path, p.serial) }
    }

    private func open(_ path: String, _ serial: String) {
        let f = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard f >= 0 else { return }
        guard ioctl(f, TIOCEXCL) == 0 else { Darwin.close(f); return }
        var t = termios()
        tcgetattr(f, &t); cfmakeraw(&t); tcsetattr(f, TCSANOW, &t)
        fd = f
        let s = DispatchSource.makeReadSource(fileDescriptor: f, queue: queue)
        s.setEventHandler { [weak self] in self?.receive() }
        s.setCancelHandler { Darwin.close(f) }
        s.resume()
        source = s
        DispatchQueue.main.async { self.onConnect(true, serial) }
    }

    private func drop() {
        guard fd >= 0 else { return }
        fd = -1
        source?.cancel(); source = nil
        buffer.removeAll(); outbox.removeAll()
        DispatchQueue.main.async { self.onConnect(false, "") }
    }

    private func flush() {
        guard fd >= 0 else { outbox.removeAll(); return }
        while !outbox.isEmpty {
            let n = outbox.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
            if n > 0 { outbox.removeFirst(n); continue }
            if errno == EAGAIN { queue.asyncAfter(deadline: .now() + 0.01) { self.flush() } } else { drop() }
            return
        }
    }

    private func receive() {
        var chunk = [UInt8](repeating: 0, count: 4096)
        let n = read(fd, &chunk, chunk.count)
        if n <= 0 { if n == 0 || errno != EAGAIN { drop() }; return }
        buffer.append(contentsOf: chunk[0..<n])
        while let nl = buffer.firstIndex(of: 10) {
            let line = String(decoding: buffer[buffer.startIndex..<nl], as: UTF8.self)
            buffer = Data(buffer[(nl + 1)...])
            // CircuitPython can put terminal codes ahead of our text, so look for the marker.
            guard let at = line.range(of: "@@") else { continue }
            let parts = line[at.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 1)
            guard let word = parts.first else { continue }
            let rest = parts.count > 1 ? String(parts[1]) : ""
            if word == "down" || word == "up", let i = Int(rest), (0..<16).contains(i) { onKey(i, word == "down") }
            DispatchQueue.main.async { self.onLine(String(word), rest) }
        }
    }

    static func findPort() -> (path: String, serial: String)? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOSerialBSDServiceValue), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            func up<T>(_ key: String) -> T? {
                IORegistryEntrySearchCFProperty(s, kIOServicePlane, key as CFString, kCFAllocatorDefault,
                    IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? T
            }
            let vendor: Int? = up("idVendor"), product: Int? = up("idProduct")
            if vendor == 0x239A, product == 0x80F4,
               let p = IORegistryEntryCreateCFProperty(s, kIOCalloutDeviceKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String {
                return (p, up("USB Serial Number") ?? up("kUSBSerialNumberString") ?? "")
            }
        }
        return nil
    }
}
