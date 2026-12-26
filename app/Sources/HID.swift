import AppKit

/// USB key numbers, and how they map to Mac key presses and names.
enum HID {
    static let control = 0xE0, shift = 0xE1, option = 0xE2, command = 0xE3
    static let modifiers = [(control, "⌃"), (option, "⌥"), (shift, "⇧"), (command, "⌘")]

    struct Media: Identifiable { let code: Int, name: String; var id: Int { code } }
    static let media = [
        Media(code: 0xCD, name: "Play / Pause"), Media(code: 0xB5, name: "Next track"),
        Media(code: 0xB6, name: "Previous track"), Media(code: 0xE9, name: "Volume up"),
        Media(code: 0xEA, name: "Volume down"), Media(code: 0xE2, name: "Mute"),
        Media(code: 0x6F, name: "Brightness up"), Media(code: 0x70, name: "Brightness down"),
    ]

    static let mouse = [
        Media(code: 1, name: "Click"), Media(code: 8, name: "Double-click"), Media(code: 2, name: "Right-click"),
        Media(code: 4, name: "Middle click"), Media(code: 16, name: "Scroll up"), Media(code: 32, name: "Scroll down"),
    ]

    struct Key: Identifiable { let code: Int, name: String, mac: UInt16; var id: Int { code } }
    static let keys: [Key] = {
        let letters: [UInt16] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]
        let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]
        let fkeys: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        var k = letters.enumerated().map { Key(code: 4 + $0.offset, name: String(UnicodeScalar(UInt8(65 + $0.offset))), mac: $0.element) }
        k += digits.enumerated().map { Key(code: 0x1E + $0.offset, name: String(($0.offset + 1) % 10), mac: $0.element) }
        let rest: [(Int, String, UInt16)] = [
            (0x28, "Return", 36), (0x29, "Esc", 53), (0x2A, "Delete", 51), (0x2B, "Tab", 48), (0x2C, "Space", 49),
            (0x2D, "-", 27), (0x2E, "=", 24), (0x2F, "[", 33), (0x30, "]", 30), (0x31, "\\", 42), (0x33, ";", 41),
            (0x34, "'", 39), (0x35, "`", 50), (0x36, ",", 43), (0x37, ".", 47), (0x38, "/", 44),
            (0x4F, "→", 124), (0x50, "←", 123), (0x51, "↓", 125), (0x52, "↑", 126),
            (0x4A, "Home", 115), (0x4D, "End", 119), (0x4B, "Page Up", 116), (0x4E, "Page Down", 121), (0x4C, "Fwd Delete", 117),
        ]
        k += rest.map { Key(code: $0.0, name: $0.1, mac: $0.2) }
        k += fkeys.enumerated().map { Key(code: 0x3A + $0.offset, name: "F\($0.offset + 1)", mac: $0.element) }
        return k
    }()

    static func isModifier(_ c: Int) -> Bool { (0xE0...0xE7).contains(c) }

    static func describe(_ codes: [Int]) -> String {
        let mods = modifiers.filter { codes.contains($0.0) }.map(\.1).joined()
        let rest = codes.filter { !isModifier($0) }.map { c in keys.first { $0.code == c }?.name ?? "?" }
        let s = mods + rest.joined(separator: " ")
        return s.isEmpty ? "No keys" : s
    }

    static func codes(from e: NSEvent) -> [Int]? {
        guard let key = keys.first(where: { $0.mac == e.keyCode }) else { return nil }
        let f = e.modifierFlags
        var c: [Int] = []
        if f.contains(.control) { c.append(control) }
        if f.contains(.option) { c.append(option) }
        if f.contains(.shift) { c.append(shift) }
        if f.contains(.command) { c.append(command) }
        return c + [key.code]
    }
}
