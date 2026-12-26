import SwiftUI

struct MusicPanel: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    private let four = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        Panel {
            Card {
                HStack(spacing: 14) {
                    Image(systemName: "music.note").font(.system(size: 24, weight: .bold)).foregroundStyle(.white).frame(width: 52, height: 52)
                        .background(music.kit.gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Music mode").font(.title3.weight(.semibold))
                        Text(music.on ? "Playing \(music.kit.name)" : "Turn your keys into an instrument").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Toggle("Music mode", isOn: $music.on).labelsHidden().toggleStyle(.switch).controlSize(.large)
                }
                if !music.trouble.isEmpty { Note(music.trouble, warning: true) }
                else if music.on, music.macIsSilent { Note("Your Mac is muted or turned all the way down, so you won't hear the keys.", warning: true) }
                if music.on {
                    Label("Hold all 4 corner keys to get your shortcuts back", systemImage: "square.grid.3x3.topleft.filled").font(.caption).foregroundStyle(.secondary)
                    Label("Hold the 4 middle keys for the next sound", systemImage: "square.grid.3x3.middle.filled").font(.caption).foregroundStyle(.secondary)
                    if music.bluetooth { Note("Bluetooth sound arrives a little late. Use the Mac's speakers or a cable for keys that feel instant.", warning: true) }
                } else {
                    Note("Your shortcuts pause while it's on, and come back when you turn it off.")
                }
            }
            Card(title: "Sound") {
                LazyVGrid(columns: four, spacing: 8) {
                    ForEach(Kit.all) { k in
                        Tile(title: k.name, on: music.kitID == k.id) { if music.kitID == k.id { music.hello() } else { music.kitID = k.id } } picture: {
                            Image(systemName: k.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(k.gradient)
                        }.help("Pick \(k.name), or click it again to hear it")
                    }
                }
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: $music.volume, in: 0...1) { Text("Volume") }.labelsHidden()
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }.help("How loud the keys play, on top of the Mac's own volume")
            }
            Card(title: "Light show") {
                LazyVGrid(columns: four, spacing: 8) {
                    ForEach(LightShow.all, id: \.id) { s in
                        Tile(title: s.name, on: music.showID == s.id) { if music.showID == s.id, music.on { music.hello() } else { music.showID = s.id } } picture: {
                            MiniShow(name: s.id, colours: music.kit.colours)
                        }
                    }
                }
            }
            Card(title: "Beat") {
                LazyVGrid(columns: four, spacing: 8) {
                    ForEach(Beat.all) { b in
                        Tile(title: b.name, on: music.beatID == b.id) { music.beatID = b.id } picture: {
                            Image(systemName: b.symbol).font(.system(size: 17, weight: .medium))
                        }
                    }
                }
                if music.beatID != "off" || music.arp {
                    HStack {
                        Image(systemName: "tortoise").foregroundStyle(.secondary)
                        Slider(value: Binding(get: { music.tempo }, set: { music.tempo = $0.rounded() }), in: 60...180) { Text("Tempo") }.labelsHidden()
                        Image(systemName: "hare").foregroundStyle(.secondary)
                        Text("\(Int(music.tempo))").font(.callout.monospacedDigit()).frame(width: 30, alignment: .trailing)
                    }.help("Beats per minute")
                }
                Row(title: "Arpeggio") { Toggle("Arpeggio", isOn: $music.arp).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                Note(music.on ? "With Arpeggio on, hold a few keys and they play one after another, in time." : "Drums play along while Music mode is on. With Arpeggio, keys you hold play one after another.")
            }
        }
    }
}

extension Kit {
    var gradient: LinearGradient {
        LinearGradient(colors: [0.0, 0.5, 1].map { Color(hue: (hues.0 + (hues.1 - hues.0) * $0 + 1).truncatingRemainder(dividingBy: 1), saturation: 0.72, brightness: 1) },
                       startPoint: .bottomLeading, endPoint: .topTrailing)
    }
}

/// A tiny pad that keeps playing one light show.
struct MiniShow: View {
    let name: String, colours: [RGB]
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var demo = Demo()

    final class Demo {
        let show = LightShow()
        private var last = 0
        func colours(_ name: String, _ palette: [RGB]) -> [RGB] {
            show.set(name, palette)
            let now = LightShow.now, turn = now / 900
            if turn != last {
                last = turn
                show.press([9, 2, 4, 15, 6, 12, 1, 10][turn % 8])
                if turn % 2 == 0 { show.beat() }
            }
            show.levels = (0..<4).map { Int(120 + 120 * sin(Double(now) / 260 + Double($0) * 1.4)) }
            return show.colours(at: now)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: calm)) { _ in
            let c = calm ? colours : demo.colours(name, colours)
            MiniPad { c[$0].color() }
        }
    }
}

/// The pad on screen while music mode is on: every key shows its note and can be played with the mouse.
struct MusicKeys: View {
    let cell: CGFloat, gap: CGFloat
    @ObservedObject private var music = Music.shared
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let kit = music.kit, names = kit.labels
        TimelineView(.animation(minimumInterval: 1 / 40, paused: calm)) { _ in
            let lights = calm ? kit.colours : music.show.colours()
            VStack(spacing: gap) {
                ForEach(0..<4, id: \.self) { r in
                    HStack(spacing: gap) { ForEach(0..<4, id: \.self) { c in cap(r * 4 + c, lights[r * 4 + c], names) } }
                }
            }
        }
    }

    func cap(_ i: Int, _ light: RGB, _ names: [String]) -> some View {
        let down = store.down.contains(i) || music.clicked.contains(i), color = light.color(), name = names[Kit.note(for: i)]
        let shape = RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous), strong = Double(max(light.r, light.g, light.b)) / 255
        return Text(name).font(.system(size: cell * (name.count > 5 ? 0.155 : 0.2), weight: .semibold, design: .rounded)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            .foregroundStyle(color.ink).padding(cell * 0.07)
            .frame(width: cell, height: cell)
            .background(shape.fill(RadialGradient(colors: [color, color.mix(with: .black, by: 0.28)], center: .center, startRadius: cell * 0.1, endRadius: cell * 0.75)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .shadow(color: color.opacity(strong * 0.9), radius: 6 + 18 * strong)
            .scaleEffect(down ? 0.94 : 1)
            .contentShape(shape)
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in music.click(i, down: true) }.onEnded { _ in music.click(i, down: false) })
            .accessibilityElement().accessibilityLabel(name).accessibilityAddTraits(.isButton)
            .accessibilityAction { music.click(i, down: true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { music.click(i, down: false) } }
    }
}
