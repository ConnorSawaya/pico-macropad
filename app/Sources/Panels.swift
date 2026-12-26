import SwiftUI

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    private static var start: UnitPoint { ProcessInfo.processInfo.environment["MACROPAD_SCROLL"] == nil ? .top : .bottom }  // for pictures
    var body: some View { ScrollView { VStack(spacing: 12) { content }.padding(.horizontal, 14).padding(.bottom, 16) }.defaultScrollAnchor(Self.start) }
}

struct KeyPanel: View {
    @EnvironmentObject var store: Store
    @State private var mode = ProcessInfo.processInfo.environment["MACROPAD_MODE"] ?? "Tap"
    var body: some View {
        let key = store.key, color = Color(hex: key.color)
        Panel {
            Card {
                HStack(spacing: 14) {
                    ActionIcon(action: key.tap, size: 21).foregroundStyle(color.mix(with: .black, by: 0.3).ink).padding(4)
                        .frame(width: 58, height: 58)
                        .background(color.mix(with: .black, by: 0.3), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Key \(store.selected + 1)").font(.caption).foregroundStyle(.secondary)
                        TextField("Label", text: $store.key.name, prompt: Text(key.tap.summary(store.config.layers)))
                            .textFieldStyle(.roundedBorder).controlSize(.large)
                    }
                }
                Swatches(hex: $store.key.color)
                HStack {
                    Button("Color whole row") { paint { $0 / 4 == store.selected / 4 } }
                    Button("Color every key") { paint { _ in true } }
                }.controlSize(.small)
            }
            Card {
                Picker("Action for", selection: $mode) { ForEach(["Tap", "Double tap", "Hold"], id: \.self) { Text($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                switch mode {
                case "Hold": ActionEditor(action: $store.key.hold, isHold: true)
                case "Double tap":
                    ActionEditor(action: Binding(get: { store.key.double ?? Action() }, set: { store.key.double = $0.kind == .none ? nil : $0 }))
                default: ActionEditor(action: $store.key.tap, renamed: { store.key.name = $0 })
                }
                if mode == "Tap", key.tap.kind == .layer, key.tap.momentary == true, key.hold.kind != .none || key.double != nil {
                    Note("“Only while held” can't work on a tap when this key also has a hold or double-tap action. Put the layer on Hold instead.", warning: true)
                }
                if key.double != nil { Note("A tap waits a moment on this key, in case a second one follows.") }
                else if key.hold.kind != .none { Note("Because this key has a hold action, its tap action runs when you let go.") }
            }
        }
        .id("\(store.layer)-\(store.selected)")
    }
    func paint(_ match: (Int) -> Bool) {
        var l = store.config.layers[store.layer]
        for i in 0..<16 where match(i) { l.keys[i].color = store.key.color }
        store.config.layers[store.layer] = l
    }
}

struct LightsPanel: View {
    @EnvironmentObject var store: Store
    static let effects = [("static", "Solid"), ("breathe", "Breathe"), ("wave", "Wave"), ("rainbow", "Rainbow"), ("twinkle", "Twinkle"), ("ripple", "Ripple"), ("off", "Off")]
    var body: some View {
        Panel {
            Card(title: "Effect") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(Self.effects, id: \.0) { e in
                        Tile(title: e.1, on: store.config.effect == e.0) { store.config.effect = e.0 } picture: { MiniEffect(effect: e.0) }
                    }
                }
                slider("Brightness", "sun.min", "sun.max.fill", Binding(get: { Double(store.config.brightness) }, set: { store.config.brightness = Int($0) }), 1...31)
                if !["static", "off"].contains(store.config.effect) { slider("Speed", "tortoise", "hare", Binding(get: { store.config.speed }, set: { store.config.speed = ($0 * 10).rounded() / 10 }), 1...10) }
            }
            Card(title: "Themes") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(Theme.all) { t in
                        Tile(title: t.name, on: (0..<16).allSatisfy { store.config.layers[store.layer].keys[$0].color == t.color($0) }) { apply(t) } picture: {
                            MiniPad { Color(hex: t.color($0)) }
                        }
                    }
                }
                Note("A theme recolors all 16 keys on this layer. Undo brings your colors back.")
            }
            Card(title: "When a key is pressed") {
                Swatches(hex: $store.config.pressed)
                Row(title: "Fade back slowly") { Toggle("Fade back slowly", isOn: $store.config.fade).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            }
            Card(title: "Sleep") {
                Row(title: "Turn lights off after") {
                    Picker("Turn lights off after", selection: $store.config.sleep_min) {
                        Text("Never").tag(0.0)
                        ForEach([1.0, 5, 10, 30, 60], id: \.self) { Text("\(Int($0)) min").tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
        }
    }
    func slider(_ name: String, _ low: String, _ high: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.callout)
            HStack {
                Image(systemName: low).foregroundStyle(.secondary)
                Slider(value: v, in: r) { Text(name) }.labelsHidden()
                Image(systemName: high).foregroundStyle(.secondary)
            }
        }
    }
    func apply(_ t: Theme) {
        var l = store.config.layers[store.layer]
        for i in 0..<16 { l.keys[i].color = t.color(i) }
        store.config.layers[store.layer] = l
    }
}

struct MiniPad: View {
    let color: (Int) -> Color
    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { r in
                HStack(spacing: 2) { ForEach(0..<4, id: \.self) { c in RoundedRectangle(cornerRadius: 1.2).fill(color(r * 4 + c)).frame(width: 4.5, height: 4.5) } }
            }
        }
    }
}

struct MiniEffect: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var calm
    let effect: String
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: calm || ["static", "off"].contains(effect))) { t in
            let keys = store.config.layers[store.layer].keys
            let now = t.date.timeIntervalSinceReferenceDate
            MiniPad { i in
                effect == "off" ? Color.primary.opacity(0.2)
                    : lightColor(i, base: Color(hex: keys[i].color), effect: effect, speed: store.config.speed, now: now,
                                 presses: [5: (now / 2).rounded(.down) * 2])
            }
        }
    }
}

struct PadPanel: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Panel {
            Card(title: "Direction") {
                Picker("Rotate layout", selection: $store.config.rotate) { ForEach(0..<4, id: \.self) { Text("\($0 * 90)°").tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                Note("Rotate if the keys here don't match how the pad sits on your desk.")
            }
            Card(title: "Timing") {
                Stepper("Count as a hold after \(store.config.hold_ms) ms", value: $store.config.hold_ms, in: 150...1500, step: 50)
                Stepper("Spotlight delay \(store.config.spotlight_ms) ms", value: $store.config.spotlight_ms, in: 100...1500, step: 50)
                Note("The Spotlight delay only matters when this app isn't running.")
            }
            Card(title: "Instant app opening") {
                Label(store.instant ? "Working now" : "The pad isn't connected", systemImage: store.instant ? "bolt.fill" : "bolt.slash")
                    .foregroundStyle(store.instant ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                Row(title: "Open Macro Pad at login") { Toggle("Open Macro Pad at login", isOn: $store.opensAtLogin).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                Note("Apps open instantly while Macro Pad is running, even with this window closed. If it isn't running, the pad has to type the name into Spotlight instead. Opening it at login keeps it instant.")
            }
        }
    }
}
