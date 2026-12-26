import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    @State var tab = ProcessInfo.processInfo.environment["MACROPAD_TAB"] ?? "Key"
    @State private var importing = false
    @State private var exporting = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 22) {
                LayerBar().disabled(!store.loaded || music.on).opacity(music.on ? 0.4 : 1)
                PadView().frame(maxWidth: 600, maxHeight: 600).disabled(!store.loaded && !music.on)
                    .saturation(store.connected || music.on ? 1 : 0.25).opacity(store.connected || music.on ? 1 : 0.6)
                StatusPill()
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                // The desk picks up a little of the selected key's light.
                RadialGradient(colors: [(music.on ? music.kit.colours[6].color() : Color(hex: store.key.color)).opacity(music.on ? 0.2 : store.connected ? 0.13 : 0), .clear], center: .center, startRadius: 60, endRadius: 560)
                    .animation(.easeOut(duration: 0.35), value: store.key.color).ignoresSafeArea()
            }
            Divider()
            VStack(spacing: 0) {
                Picker("Section", selection: $tab) { ForEach(["Key", "Lights", "Music", "Pad"], id: \.self) { Text($0) } }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.large).padding(14)
                switch tab {
                case "Lights": LightsPanel()
                case "Music": MusicPanel()
                case "Pad": PadPanel()
                default: KeyPanel()
                }
            }
            .disabled(!store.loaded && tab != "Music")
            .frame(width: 380)
            .background(.background.secondary)
        }
        .frame(minWidth: 900, minHeight: 640)
        .onDisappear { store.testing = false }  // or every key would stay paused with the window closed
        .navigationTitle("Macro Pad")
        .toolbar {
            Toggle(isOn: $music.on) { Label("Music", systemImage: "music.note").labelStyle(.titleAndIcon) }
                .help("Turn the keys into an instrument")
                .onChange(of: music.on) { if music.on { tab = "Music" } }
            Toggle(isOn: $store.testing) { Label("Test Keys", systemImage: "hand.tap").labelStyle(.titleAndIcon) }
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
            Text(state.2).lineLimit(1)
            if store.saveState == .failed && store.connected { Button("Save Again") { store.saveAgain() }.controlSize(.small) }
        }
        .font(.callout).padding(.horizontal, 14).frame(height: 32)
        .background(.primary.opacity(0.06), in: Capsule())
    }
}

struct LayerBar: View {
    @EnvironmentObject var store: Store
    @State private var renaming: Int?
    @State private var name = ""

    var body: some View {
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
        .alert("Rename layer", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Rename") { if let i = renaming { store.rename(i, to: name) } }
            Button("Cancel", role: .cancel) {}
        }
    }
}
