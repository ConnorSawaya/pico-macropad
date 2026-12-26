import SwiftUI

/// How a layout's lights look at a moment in time. Mirrors lights() in device/code.py.
func lightColor(_ i: Int, base: Color, effect: String, speed: Double, now: Double, presses: [Int: Double] = [:], pressed: Color = .white) -> Color {
    let t = now * speed, step = Double(i % 4 + i / 4)
    switch effect {
    case "off": return Color(white: 0.12)
    case "breathe": return base.mix(with: .black, by: 0.45 - 0.45 * sin(t * 0.8))
    case "wave": return base.mix(with: .black, by: 0.45 - 0.45 * sin(t - step * 0.8))
    case "rainbow": return Color(hue: (t * 0.05 + step / 8).truncatingRemainder(dividingBy: 1), saturation: 1, brightness: 1)
    case "twinkle": return base.mix(with: .black, by: 0.45 - 0.45 * sin(t * (0.5 + Double(i * 7 % 16) / 16) + Double(i) * 2.4))
    case "ripple":
        var c = base.mix(with: .black, by: 0.6)
        for (p, at) in presses where now - at < 1.2 && now >= at {
            let gap = abs(hypot(Double(i % 4 - p % 4), Double(i / 4 - p / 4)) - (now - at) * (2 + speed))
            if gap < 1 { c = c.mix(with: pressed, by: (1 - gap) * (1 - (now - at) / 1.2)) }
        }
        return c
    default: return base
    }
}

struct PadView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var hover: Int?
    @State private var target: Int?

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height), gap = side * 0.028, edge = side * 0.055
            let cell = (side - edge * 2 - gap * 3) / 4
            if music.on {
                MusicKeys(cell: cell, gap: gap).frame(width: side, height: side).background { shell(side) }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else { TimelineView(.animation(minimumInterval: 1 / 20, paused: calm || ["static", "off"].contains(store.config.effect))) { t in
                let now = t.date.timeIntervalSinceReferenceDate
                VStack(spacing: gap) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: gap) { ForEach(0..<4, id: \.self) { c in cap(r * 4 + c, now, cell) } }
                    }
                }
                .frame(width: side, height: side)
                .background { shell(side) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    func shell(_ side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.07, style: .continuous)
        return shape.fill(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.07)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
            .shadow(color: .black.opacity(0.45), radius: 28, y: 16)
    }

    func cap(_ i: Int, _ now: Double, _ cell: CGFloat) -> some View {
        let cfg = store.config, key = cfg.layers[min(store.layer, cfg.layers.count - 1)].keys[i]
        let isDown = store.down.contains(i), picked = store.selected == i
        let light = isDown ? Color(hex: cfg.pressed) : lightColor(i, base: Color(hex: key.color), effect: cfg.effect, speed: cfg.speed, now: now, presses: store.presses, pressed: Color(hex: cfg.pressed))
        let face = light.mix(with: .black, by: isDown ? 0.08 : 0.3)
        let title = key.name.isEmpty ? key.tap.summary(cfg.layers) : key.name
        let glow = cfg.effect == "off" && !isDown ? 0 : 0.25 + 0.4 * Double(cfg.brightness) / 31
        let shape = RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous)
        let named = cell >= 62, detailed = cell >= 80      // small keys drop their small print first, then their name
        return Button { store.selected = i } label: {
            VStack(spacing: cell * 0.05) {
                ActionIcon(action: key.tap, size: cell * (named ? 0.24 : 0.36)).frame(height: cell * (named ? 0.34 : 0.5))
                if named, key.tap.kind != .none || !key.name.isEmpty {
                    Text(title).font(.system(size: max(9.5, cell * 0.115), weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                if detailed, let d = key.double, d.kind != .none {
                    HStack(spacing: 3) { Image(systemName: "2.circle.fill"); Text(d.summary(cfg.layers)) }
                        .font(.system(size: max(10, cell * 0.09), weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).opacity(0.85)
                        .help("When double-tapped: \(d.summary(cfg.layers))")
                }
                if detailed, key.hold.kind != .none {
                    HStack(spacing: 3) { Image(systemName: "hand.tap.fill"); Text(key.hold.summary(cfg.layers)) }
                        .font(.system(size: max(10, cell * 0.09), weight: .medium)).lineLimit(1).minimumScaleFactor(0.75).opacity(0.85)
                        .help("When held: \(key.hold.summary(cfg.layers))")
                }
            }
            .foregroundStyle(face.ink)
            .padding(cell * 0.07)
            .frame(width: cell, height: cell)
            .background(shape.fill(RadialGradient(colors: [face, face.mix(with: .black, by: 0.3)], center: .center, startRadius: cell * 0.1, endRadius: cell * 0.75)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(hover == i ? 0.65 : 0.38), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .shadow(color: light.opacity(isDown ? 1 : glow), radius: isDown ? 26 : 12)
            .overlay(shape.inset(by: -4).stroke(target == i ? Color.accentColor : .white, lineWidth: picked || target == i ? 2.5 : 0))
            .scaleEffect(isDown ? 0.94 : 1)
            .animation(calm ? nil : isDown ? .easeOut(duration: 0.04) : .easeOut(duration: cfg.fade ? 0.5 : 0.12), value: isDown)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? i : (hover == i ? nil : hover) }
        .help(named ? "" : title)
        .accessibilityLabel("Key \(i + 1), \(title)")
        .accessibilityAddTraits(picked ? .isSelected : [])
        .draggable("macropad-key:\(i)")
        .dropDestination(for: String.self) { items, _ in
            guard let s = items.first, s.hasPrefix("macropad-key:"), let from = Int(s.dropFirst(13)), (0..<16).contains(from), from != i else { return false }
            store.swapKeys(from, i)
            return true
        } isTargeted: { on in target = on ? i : (target == i ? nil : target) }
        .contextMenu {
            Button("Copy Key") { store.copied = key }
            Button("Paste Key") { if let k = store.copied { store.selected = i; store.key = k } }.disabled(store.copied == nil)
            Divider()
            Button("Clear Key") { store.selected = i; store.key = PadKey() }
        }
    }
}
