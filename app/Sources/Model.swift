import SwiftUI
import UniformTypeIdentifiers

/// One thing a key can do. Matches the action objects in the pad's config.json.
struct Action: Codable, Identifiable {
    enum Kind: String, CaseIterable {
        case none, keys, app, url, file, text, media, layer, macro, wait, mouse, shortcut, music
        var title: String {
            switch self {
            case .none: "Nothing"
            case .keys: "Keyboard shortcut"
            case .app: "Open app"
            case .url: "Open website"
            case .file: "Open file or folder"
            case .text: "Type text"
            case .media: "Media key"
            case .layer: "Switch layer"
            case .macro: "Macro (several steps)"
            case .wait: "Wait"
            case .mouse: "Mouse"
            case .shortcut: "Run a Shortcut"
            case .music: "Music mode"
            }
        }
    }
    var id = UUID()
    var type = "none"
    var codes: [Int]?
    var code: Int?
    var name: String?
    var url: String?
    var path: String?
    var text: String?
    var enter: Bool?
    var layer: Int?
    var momentary: Bool?
    var ms: Int?
    var `repeat`: Bool?
    var steps: [Action]?

    enum CodingKeys: String, CodingKey {
        case type, codes, code, name, url, path, text, enter, layer, momentary, ms, `repeat`, steps
    }

    var kind: Kind { Kind(rawValue: type) ?? .none }

    static func fresh(_ kind: Kind) -> Action {
        var a = Action(type: kind.rawValue)
        switch kind {
        case .none: break
        case .keys: a.codes = [HID.command, 0x06]
        case .app: a.name = "Safari"
        case .url: a.url = "https://"
        case .file: a.path = NSHomeDirectory()
        case .text: a.text = ""; a.enter = false
        case .media: a.code = 0xCD
        case .layer: a.layer = -1
        case .macro: a.steps = []
        case .wait: a.ms = 200
        case .mouse: a.code = 1
        case .shortcut: a.name = ShortcutsApp.names.first ?? ""
        case .music: break
        }
        return a
    }

    func summary(_ layers: [Layer]) -> String {
        switch kind {
        case .none: return "Nothing"
        case .keys: return HID.describe(codes ?? [])
        case .app: return name ?? "App"
        case .url:
            let u = url ?? ""
            return URL(string: u)?.host()?.replacingOccurrences(of: "www.", with: "") ?? u
        case .file: return ((path ?? "") as NSString).lastPathComponent
        case .text: return "“\(text ?? "")”"
        case .media: return HID.media.first { $0.code == code }?.name ?? "Media"
        case .layer:
            guard let layer, layer >= 0 else { return "Next layer" }
            return layers.indices.contains(layer) ? "→ \(layers[layer].name)" : "Layer \(layer + 1)"
        case .macro: return "\(steps?.count ?? 0) steps"
        case .wait: return "Wait \(ms ?? 0) ms"
        case .mouse: return HID.mouse.first { $0.code == code }?.name ?? "Mouse"
        case .shortcut: return (name ?? "").isEmpty ? "Shortcut" : name!
        case .music: return (name ?? "").isEmpty ? "Music mode" : "♪ \(Kit.named(name!).name)"
        }
    }
}

struct PadKey: Codable {
    var name = ""
    var color = "#404040"
    var tap = Action()
    var hold = Action()
    var double: Action?
}

extension PadKey {
    /// Forgiving, so older exports and hand-edited files still open.
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? name
        color = Self.color(try c.decodeIfPresent(String.self, forKey: .color) ?? "") ?? color
        tap = try c.decodeIfPresent(Action.self, forKey: .tap) ?? tap
        hold = try c.decodeIfPresent(Action.self, forKey: .hold) ?? hold
        double = try c.decodeIfPresent(Action.self, forKey: .double)
    }

    /// The pad only understands #RRGGBB.
    static func color(_ s: String) -> String? {
        s.count == 7 && s.first == "#" && s.dropFirst().allSatisfy(\.isHexDigit) ? s.uppercased() : nil
    }
}

struct Layer: Codable {
    var name: String
    var keys = Array(repeating: PadKey(), count: 16)
}

struct Config: Codable {
    var version = 1
    var brightness = 6
    var effect = "static"
    var speed = 4.0
    var fade = true
    var pressed = "#FFFFFF"
    var sleep_min = 0.0
    var hold_ms = 400
    var spotlight_ms = 700
    var rotate = 0
    var natural = true   // the Mac's "natural scrolling", which turns the wheel round
    var system = "mac"   // how the pad opens things by itself: "windows" is for the web app
    var layers = [Layer(name: "Main")]

    var json: Data { Self.encode(self) }

    static func encode(_ v: some Encodable) -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? e.encode(v)) ?? Data()
    }

    /// Everything outside the layers.
    struct Top: Encodable {
        let version: Int, brightness: Int, effect: String, speed: Double, fade: Bool, pressed: String
        let sleep_min: Double, hold_ms: Int, spotlight_ms: Int, rotate: Int, natural: Bool, system: String
    }
    var top: Top {
        Top(version: version, brightness: brightness, effect: effect, speed: speed, fade: fade, pressed: pressed,
            sleep_min: sleep_min, hold_ms: hold_ms, spotlight_ms: spotlight_ms, rotate: rotate, natural: natural, system: system)
    }

    static func parse(_ data: Data) throws -> Config {
        let c = try JSONDecoder().decode(Config.self, from: data)
        guard !c.layers.isEmpty, c.layers.allSatisfy({ $0.keys.count == 16 }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return c
    }

    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        brightness = try c.decodeIfPresent(Int.self, forKey: .brightness) ?? brightness
        effect = try c.decodeIfPresent(String.self, forKey: .effect) ?? effect
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? speed
        fade = try c.decodeIfPresent(Bool.self, forKey: .fade) ?? fade
        pressed = try c.decodeIfPresent(String.self, forKey: .pressed) ?? pressed
        sleep_min = try c.decodeIfPresent(Double.self, forKey: .sleep_min) ?? sleep_min
        hold_ms = try c.decodeIfPresent(Int.self, forKey: .hold_ms) ?? hold_ms
        spotlight_ms = try c.decodeIfPresent(Int.self, forKey: .spotlight_ms) ?? spotlight_ms
        rotate = try c.decodeIfPresent(Int.self, forKey: .rotate) ?? rotate
        natural = try c.decodeIfPresent(Bool.self, forKey: .natural) ?? false
        system = try c.decodeIfPresent(String.self, forKey: .system) ?? "mac"
        pressed = PadKey.color(pressed) ?? "#FFFFFF"
        layers = try c.decode([Layer].self, forKey: .layers)
    }
    init() {}

    static var starter: Config {
        guard let u = Bundle.main.url(forResource: "config", withExtension: "json"),
              let d = try? Data(contentsOf: u), let c = try? parse(d) else { return Config() }
        return c
    }
}

extension Color {
    init(hex: String) {
        let n = Int(hex.dropFirst(), radix: 16) ?? 0
        self.init(.sRGB, red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        func b(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", b(c.redComponent), b(c.greenComponent), b(c.blueComponent))
    }
}

struct JSONFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data
    init(_ d: Data) { data = d }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
