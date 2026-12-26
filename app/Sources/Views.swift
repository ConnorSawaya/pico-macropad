import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    @State var tab = ProcessInfo.processInfo.environment["MACROPAD_TAB"] ?? "Key"
    @State private var mode = ProcessInfo.processInfo.environment["MACROPAD_MODE"] ?? "Tap"
    @State private var small = false  // no room for words in the toolbar
    @State private var importing = false
    @State private var exporting = false

    /// Narrow windows stack the settings under the pad, and the whole page scrolls. Wider ones put them side by side.
    static let sideBySide: CGFloat = 760

    var body: some View {
        GeometryReader { g in
            if g.size.width < Self.sideBySide { stacked(g.size) } else { beside(g.size) }
        }
        .frame(minWidth: 340, minHeight: 360)
        .onGeometryChange(for: Bool.self) { $0.size.width < 620 } action: { small = $0 }
        .onDisappear { store.testing = false }  // or every key would stay paused with the window closed
        .navigationTitle("Macro Pad")
        .toolbar {
            Toggle(isOn: $music.on) { ToolLabel(title: "Music", symbol: "music.note", small: small) }
                .help("Turn the keys into an instrument")
                .onChange(of: music.on) { if music.on { tab = "Music" } }
            Toggle(isOn: $store.testing) { ToolLabel(title: "Test Keys", symbol: "hand.tap", small: small) }
                .help("Press keys on the pad to find them here without running their actions")
                .disabled(!store.connected)
            Button { store.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                .disabled(store.undoStack.isEmpty).help("Undo")
            Menu {
                Button("Restore Starter Layout") { store.load(.starter) }.disabled(!store.loaded)
                Divider()
                Button("Import Layout…") { importing = true }.disabled(!store.loaded)
                Button("Export Layout…") { exporting = true }
            } label: { Label("More", systemImage: "ellipsis.circle") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            guard let u = try? r.get() else { return }
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            do { store.load(try Config.parse(Data(contentsOf: u))) } catch { store.problem = "That file isn't a Macro Pad layout." }
        }
        .fileExporter(isPresented: $exporting, document: JSONFile(store.config.json), contentType: .json, defaultFilename: "Macro Pad layout") { _ in }
        .alert("Macro Pad", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") {}
        } message: { Text(store.problem ?? "") }
    }

    private func beside(_ size: CGSize) -> some View {
        let panel = min(520, max(size.width < 860 ? 330 : 376, size.width * 0.33))
        return HStack(spacing: 0) {
            pad(CGSize(width: size.width - panel - 1, height: size.height))
            Divider()
            VStack(spacing: 0) { tabs; settings }
                .frame(width: panel)
                .background(.background.secondary)
        }
    }

    private func stacked(_ size: CGSize) -> some View {
        // The tabs always peek out at the bottom, so it's clear that there's more below.
        let most = min(size.height - 62, 380), height = min(size.width + 110, max(size.height * 0.66, most))
        return ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                pad(CGSize(width: size.width, height: height))
                Section { settings.frame(maxWidth: 640).environment(\.stacked, true) } header: {
                    tabs.frame(maxWidth: .infinity).background(.bar)
                }
            }
        }
    }

    /// The pad as large as it fits, with its layers above and its status below.
    private func pad(_ area: CGSize) -> some View {
        let short = area.height < 440, gap: CGFloat = short ? 9 : area.height < 620 ? 14 : 20
        return VStack(spacing: gap) {
            if !short || store.config.layers.count > 1 { LayerBar().disabled(!store.loaded || music.on).opacity(music.on ? 0.4 : 1) }
            PadView().frame(maxWidth: 1100).disabled(!store.loaded && !music.on)
                .saturation(store.connected || music.on ? 1 : 0.25).opacity(store.connected || music.on ? 1 : 0.6)
            StatusPill()
        }
        .padding(.horizontal, min(32, area.width * 0.045)).padding(.vertical, gap + 3)
        .frame(width: area.width, height: area.height)
        .background {
            // The desk picks up a little of the selected key's light.
            RadialGradient(colors: [(music.on ? music.kit.colours[6].color() : Color(hex: store.key.color)).opacity(music.on ? 0.2 : store.connected ? 0.13 : 0), .clear],
                           center: .center, startRadius: 40, endRadius: max(area.width, area.height) * 0.62)
                .animation(.easeOut(duration: 0.35), value: store.key.color).ignoresSafeArea()
        }
    }

    private var tabs: some View {
        Picker("Section", selection: $tab) { ForEach(["Key", "Lights", "Music", "Pad"], id: \.self) { Text($0) } }
            .pickerStyle(.segmented).labelsHidden().controlSize(.large).padding(14).disabled(!store.loaded && tab != "Music")
    }

    @ViewBuilder private var settings: some View {
        Group {
            switch tab {
            case "Lights": LightsPanel()
            case "Music": MusicPanel()
            case "Pad": PadPanel()
            default: KeyPanel(mode: $mode)
            }
        }
        .disabled(!store.loaded && tab != "Music")
    }
}

private struct ToolLabel: View {
    let title: String, symbol: String, small: Bool
    var body: some View {
        if small { Label(title, systemImage: symbol).labelStyle(.iconOnly) } else { Label(title, systemImage: symbol).labelStyle(.titleAndIcon) }
    }
}

extension EnvironmentValues {
    /// The settings are part of a longer page that scrolls, so they don't scroll by themselves.
    @Entry var stacked = false
}

struct StatusPill: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    var state: (String, Color, String) {
        if music.on { return ("music.note", .accentColor, store.connected ? "Music mode: \(music.kit.name). Hold all 4 corners to stop" : "Music mode: \(music.kit.name). Click the keys to play") }
        if !store.connected { return ("cable.connector.slash", .secondary, store.dirty ? "Pad unplugged. Your changes will save when it's back" : "Plug in your pad to connect") }
        if store.saveState == .failed { return ("exclamationmark.triangle.fill", .orange, "Not saved") }
        if store.testing { return ("hand.tap.fill", .accentColor, "Test mode: press a key to find it. Actions are paused") }
        if !store.note.isEmpty { return ("exclamationmark.circle.fill", .orange, store.note) }
        return store.dirty ? ("arrow.triangle.2.circlepath", .secondary, "Saving…") : ("checkmark.circle.fill", .green, "Saved to pad")
    }
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.0).foregroundStyle(state.1)
            Text(state.2).lineLimit(2).minimumScaleFactor(0.85)
            if store.saveState == .failed && store.connected { Button("Save Again") { store.saveAgain() }.controlSize(.small) }
        }
        .font(.callout).padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 32).fixedSize(horizontal: false, vertical: true)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct LayerBar: View {
    @EnvironmentObject var store: Store
    @State private var renaming: Int?
    @State private var name = ""

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar
            ScrollView(.horizontal, showsIndicators: false) { bar.padding(.trailing, 24) }
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.92), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        }
            .alert("Rename layer", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $name)
                Button("Rename") { if let i = renaming { store.rename(i, to: name) } }
                Button("Cancel", role: .cancel) {}
            }
    }

    private var bar: some View {
        HStack(spacing: 4) {
            ForEach(store.config.layers.indices, id: \.self) { i in
                let on = store.layer == i
                Button { store.layer = i } label: {
                    Text(store.config.layers[i].name).fontWeight(on ? .semibold : .regular).lineLimit(1)
                        .padding(.horizontal, 14).frame(height: 28)
                        .background(on ? AnyShapeStyle(.primary.opacity(0.16)) : AnyShapeStyle(.clear), in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(.plain).help("Right-click to rename or delete").accessibilityAddTraits(on ? .isSelected : [])
                .contextMenu {
                    Button("Rename…") { name = store.config.layers[i].name; renaming = i }
                    Button("Delete Layer", role: .destructive) { store.deleteLayer(i) }.disabled(store.config.layers.count == 1)
                }
            }
            Button { store.addLayer() } label: {
                Label("Add layer", systemImage: "plus").labelStyle(.iconOnly).frame(width: 28, height: 28).contentShape(Circle())
            }
            .buttonStyle(.plain).help("Add a layer: another full set of 16 keys").disabled(store.config.layers.count >= Store.maxLayers)
        }
        .padding(4).background(.primary.opacity(0.06), in: Capsule())
    }
}
