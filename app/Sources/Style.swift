import SwiftUI

extension Color {
    /// Text colour that stays readable on this colour.
    var ink: Color {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        func lin(_ v: CGFloat) -> Double { v <= 0.04 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(c.redComponent) + 0.7152 * lin(c.greenComponent) + 0.0722 * lin(c.blueComponent)
        return l > 0.2 ? .black.opacity(0.85) : .white
    }
}

extension Action.Kind {
    var short: String {
        switch self {
        case .none: "Nothing"
        case .keys: "Keys"
        case .app: "App"
        case .url: "Website"
        case .file: "File"
        case .text: "Text"
        case .media: "Media"
        case .layer: "Layer"
        case .macro: "Macro"
        case .wait: "Wait"
        case .mouse: "Mouse"
        case .shortcut: "Shortcuts"
        case .music: "Music"
        }
    }
    var symbol: String {
        switch self {
        case .none: "circle.slash"
        case .keys: "command"
        case .app: "square.grid.2x2.fill"
        case .url: "globe"
        case .file: "folder.fill"
        case .text: "character.cursor.ibeam"
        case .media: "playpause.fill"
        case .layer: "square.3.layers.3d"
        case .macro: "list.number"
        case .wait: "hourglass"
        case .mouse: "computermouse.fill"
        case .shortcut: "square.2.layers.3d.fill"
        case .music: "music.note"
        }
    }
}

/// What a key shows: the real app icon, a media symbol, or the shortcut itself.
struct ActionIcon: View {
    let action: Action
    var size: CGFloat = 26

    static let media: [Int: String] = [
        0xCD: "playpause.fill", 0xB5: "forward.fill", 0xB6: "backward.fill", 0xE9: "speaker.wave.3.fill",
        0xEA: "speaker.wave.1.fill", 0xE2: "speaker.slash.fill", 0x6F: "sun.max.fill", 0x70: "sun.min.fill",
    ]

    static let mouse: [Int: String] = [
        1: "cursorarrow.click", 8: "cursorarrow.click.2", 2: "contextualmenu.and.cursorarrow", 4: "computermouse.fill", 16: "arrow.up", 32: "arrow.down",
    ]

    var body: some View {
        switch action.kind {
        case .app:
            if let i = Apps.icon(action.name ?? "") {
                Image(nsImage: i).resizable().frame(width: size * 1.35, height: size * 1.35)
            } else { symbol("questionmark.app.dashed") }
        case .keys:
            Text(HID.describe(action.codes ?? [])).font(.system(size: size * 0.85, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.5)
        case .media: symbol(Self.media[action.code ?? 0] ?? "playpause.fill")
        case .mouse: symbol(Self.mouse[action.code ?? 1] ?? "computermouse.fill")
        case .none: symbol("plus").opacity(0.35)
        default: symbol(action.kind.symbol)
        }
    }
    func symbol(_ n: String) -> some View { Image(systemName: n).font(.system(size: size * 0.85, weight: .semibold)) }
}

/// A titled group in the side panel.
struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.headline) }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// As many tiles in a row as fit: four in the usual window, more when there's room.
let tileColumns = [GridItem(.adaptive(minimum: 72), spacing: 8)]

/// A selectable tile with a picture on top and a name below.
struct Tile<Picture: View>: View {
    let title: String
    let on: Bool
    let pick: () -> Void
    @ViewBuilder var picture: Picture
    @State private var hover = false
    var body: some View {
        Button(action: pick) {
            VStack(spacing: 6) {
                picture.frame(height: 22)
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(on ? Color.accentColor.opacity(0.28) : .primary.opacity(hover ? 0.11 : 0.05), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: on ? 1.5 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Row<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control
    var body: some View { HStack { Text(title); Spacer(minLength: 12); control }.frame(minHeight: 24) }
}

struct Note: View {
    let text: String
    var warning = false
    init(_ t: String, warning: Bool = false) { text = t; self.warning = warning }
    var body: some View {
        Text(text).font(.caption).foregroundStyle(warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).fixedSize(horizontal: false, vertical: true)
    }
}

struct Swatches: View {
    @Binding var hex: String
    static let colors = ["#FF0000", "#FF5A00", "#FFC800", "#00C828", "#00D2C8", "#003CFF", "#A000FF", "#FF0078", "#FFFFFF", "#000000"]
    var body: some View { ViewThatFits(in: .horizontal) { row(20); row(15) } }

    private func row(_ size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Self.colors, id: \.self) { c in
                let on = hex.uppercased() == c
                Button { hex = c } label: {
                    Circle().fill(Color(hex: c)).frame(width: size, height: size)
                        .overlay(Circle().strokeBorder(.primary.opacity(0.2)))
                        .padding(3).overlay(Circle().stroke(.primary, lineWidth: on ? 2 : 0))
                }
                .buttonStyle(.plain).accessibilityLabel("Color \(c)").accessibilityAddTraits(on ? .isSelected : [])
                Spacer(minLength: 0)
            }
            ColorPicker("Custom color", selection: Binding(get: { Color(hex: hex) }, set: { hex = $0.hex }), supportsOpacity: false)
                .labelsHidden().help("Pick any color")
        }
    }
}

struct Theme: Identifiable {
    let name: String, colors: [String]   // one colour per row, or sixteen
    var id: String { name }
    func color(_ i: Int) -> String { colors.count == 16 ? colors[i] : colors[i / 4 % colors.count] }
    static let all = [
        Theme(name: "Starter", colors: ["#003CFF", "#A000FF", "#00C828", "#FF5A00"]),
        Theme(name: "Sunset", colors: ["#FFB400", "#FF5A00", "#FF1E50", "#8C00C8"]),
        Theme(name: "Ocean", colors: ["#00FFC8", "#00B4FF", "#005AFF", "#1E00C8"]),
        Theme(name: "Forest", colors: ["#B4FF00", "#3CDC00", "#00A03C", "#007850"]),
        Theme(name: "Candy", colors: ["#FF0078", "#00D2FF", "#FF0078", "#00D2FF"]),
        Theme(name: "Ember", colors: ["#FF7800", "#FF3C00", "#FF0000", "#A00000"]),
        Theme(name: "Ice", colors: ["#FFFFFF", "#A0DCFF", "#50AAFF", "#1464FF"]),
        Theme(name: "Prism", colors: (0..<16).map { Color(hue: Double($0 % 4 + $0 / 4) / 7.5, saturation: 1, brightness: 1).hex }),
    ]
}
