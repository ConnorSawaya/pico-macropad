import SwiftUI

struct ActionEditor: View {
    @EnvironmentObject var store: Store
    @Binding var action: Action
    var isHold = false
    var isStep = false
    /// Called with a suitable label when the key starts doing something different.
    var renamed: (String) -> Void = { _ in }
    @State private var ideas = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isStep {
                Button { ideas = true } label: {
                    Label("Ready-made ideas", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .popover(isPresented: $ideas, arrowEdge: .leading) {
                    IdeaPicker { action = $0.action; renamed($0.name); ideas = false }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                    ForEach([Action.Kind.keys, .app, .url, .media, .mouse, .text, .macro, .shortcut, .file, .layer, .music, .none], id: \.self) { k in
                        Tile(title: k.short, on: action.kind == k) { if action.kind != k { action = .fresh(k); renamed("") } } picture: {
                            Image(systemName: k.symbol).font(.system(size: 17, weight: .medium))
                        }
                    }
                }
            }
            details
            if isHold, [.keys, .media, .text, .mouse].contains(action.kind) {
                Row(title: "Repeat while held") { Toggle("Repeat while held", isOn: bind(\.repeat, false)).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            }
        }
    }

    @ViewBuilder var details: some View {
        switch action.kind {
        case .none: Note(isHold ? "No extra action. Pick one above to add it." : "No action here. Pick one above.")
        case .keys: ShortcutEditor(codes: bind(\.codes, []))
        case .app: AppPicker(name: Binding(get: { action.name ?? "" }, set: { action.name = $0; renamed("") }))
        case .url:
            TextField("Address", text: bind(\.url, ""), prompt: Text("https://example.com")).textFieldStyle(.roundedBorder).controlSize(.large)
        case .file:
            HStack {
                Image(nsImage: NSWorkspace.shared.icon(forFile: action.path ?? "/")).resizable().frame(width: 28, height: 28)
                Text(((action.path ?? "") as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Choose…") {
                    let p = NSOpenPanel()
                    p.canChooseDirectories = true
                    if p.runModal() == .OK { action.path = p.url?.path }
                }
            }
        case .text:
            TextField("Text", text: Binding(get: { action.text ?? "" }, set: { action.text = Self.plain($0) }), prompt: Text("Text to type"), axis: .vertical).lineLimit(2...6).textFieldStyle(.roundedBorder)
            Row(title: "Press Return after") { Toggle("Press Return after", isOn: bind(\.enter, false)).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            if !(action.text ?? "").allSatisfy(\.isASCII) {
                Note("The pad can only type plain US keyboard characters, so accents and emoji won't work.", warning: true)
            }
            Note("Stored unprotected on the pad, so don't put passwords here.")
        case .media:
            codeGrid(HID.media, ActionIcon.media, 4)
        case .mouse:
            codeGrid(HID.mouse, ActionIcon.mouse, 6)
            Note("Clicks happen wherever the pointer is.")
        case .shortcut: ShortcutsPicker(name: Binding(get: { action.name ?? "" }, set: { action.name = $0; renamed("") }))
        case .layer:
            Row(title: "Go to") {
                Picker("Go to", selection: bind(\.layer, -1)) {
                    Text("Next layer").tag(-1)
                    ForEach(store.config.layers.indices, id: \.self) { Text(store.config.layers[$0].name).tag($0) }
                }.labelsHidden().fixedSize()
            }
            Row(title: "Only while held") { Toggle("Only while held", isOn: bind(\.momentary, false)).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            if store.config.layers.count == 1 { Note("There's only one layer so far. Add another with + above the pad.") }
        case .music:
            Row(title: "Sound") {
                Picker("Sound", selection: bind(\.name, "")) {
                    Text("Last one used").tag("")
                    ForEach(Kit.all) { Text($0.name).tag($0.id) }
                }.labelsHidden().fixedSize()
            }
            Note("Turns the keys into an instrument. Hold all 4 corner keys to get your shortcuts back. Works while this app is running.")
        case .wait: Stepper("Wait \(action.ms ?? 0) ms", value: bind(\.ms, 200), in: 50...10000, step: 50)
        case .macro: MacroEditor(steps: bind(\.steps, []))
        }
    }

    @ViewBuilder func codeGrid(_ items: [HID.Media], _ symbols: [Int: String], _ columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(items) { m in
                Button { action.code = m.code; renamed("") } label: {
                    Image(systemName: symbols[m.code] ?? "").font(.system(size: 16)).frame(maxWidth: .infinity, minHeight: 36)
                        .background(action.code == m.code ? Color.accentColor.opacity(0.28) : .primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: action.code == m.code ? 1.5 : 0))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(m.name).accessibilityLabel(m.name)
            }
        }
        Text(action.summary([])).font(.callout).foregroundStyle(.secondary)
    }

    /// macOS likes to swap in curly quotes and long dashes, which the pad can't type.
    static func plain(_ s: String) -> String {
        [("“", "\""), ("”", "\""), ("‘", "'"), ("’", "'"), ("–", "-"), ("—", "-"), ("…", "..."), ("\u{a0}", " ")]
            .reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    func bind<T>(_ path: WritableKeyPath<Action, T?>, _ empty: T) -> Binding<T> {
        Binding(get: { action[keyPath: path] ?? empty }, set: { action[keyPath: path] = $0 })
    }
}

struct ShortcutsPicker: View {
    @Binding var name: String
    @State private var names = ShortcutsApp.names
    var body: some View {
        if names.isEmpty {
            Note("No shortcuts found. Make one in Apple's Shortcuts app, then come back here.")
        } else {
            Row(title: "Shortcut") {
                Picker("Shortcut", selection: $name) {
                    if !names.contains(name) { Text(name.isEmpty ? "Choose one" : name).tag(name) }
                    ForEach(names, id: \.self) { Text($0).tag($0) }
                }.labelsHidden().frame(maxWidth: 200)
            }
        }
        HStack {
            Button("Open Shortcuts") { NSWorkspace.shared.open(URL(string: "shortcuts://")!) }
            Button("Refresh") { ShortcutsApp.refresh { names = ShortcutsApp.names } }
        }.controlSize(.small)
        Note("Runs only while this app is open or in the menu bar.")
            .onAppear { ShortcutsApp.refresh { names = ShortcutsApp.names } }
    }
}

struct AppPicker: View {
    @Binding var name: String
    @State private var open = false
    @State private var search = ""
    var matches: [String] { search.isEmpty ? Apps.names : Apps.names.filter { $0.localizedCaseInsensitiveContains(search) } }

    var body: some View {
        Button { search = ""; Apps.refresh(); open = true } label: {
            HStack(spacing: 10) {
                icon(name, 30)
                Text(name).fontWeight(.medium).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
            }
            .padding(8).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("App: \(name)")
        .popover(isPresented: $open, arrowEdge: .leading) {
            VStack(spacing: 0) {
                TextField("Search apps", text: $search).textFieldStyle(.roundedBorder).padding(10)
                    .onSubmit { if let f = matches.first { choose(f) } }
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(matches, id: \.self) { n in
                            Button { choose(n) } label: {
                                HStack { icon(n, 22); Text(n).lineLimit(1); Spacer(); if n == name { Image(systemName: "checkmark") } }
                                    .padding(.horizontal, 8).padding(.vertical, 5)
                                    .background(n == name ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 8).padding(.bottom, 8)
                }
                if matches.isEmpty { Text("No apps found").foregroundStyle(.secondary).padding() }
            }.frame(width: 280, height: 360)
        }
    }
    func choose(_ n: String) { name = n; open = false }
    @ViewBuilder func icon(_ n: String, _ s: CGFloat) -> some View {
        if let i = Apps.icon(n) { Image(nsImage: i).resizable().frame(width: s, height: s) }
        else { Image(systemName: "questionmark.app.dashed").font(.system(size: s * 0.8)) }
    }
}

struct ShortcutEditor: View {
    @Binding var codes: [Int]
    @State private var monitor: Any?

    var body: some View {
        let mods = HID.modifiers.filter { codes.contains($0.0) }.map(\.1)
        let rest = codes.filter { !HID.isModifier($0) }.map { c in HID.keys.first { $0.code == c }?.name ?? "?" }
        Button { monitor == nil ? record() : stop() } label: {
            HStack(spacing: 6) {
                if monitor != nil {
                    Text("Press the shortcut…").fontWeight(.medium).frame(height: 34)
                } else {
                    ForEach(Array((mods + rest).enumerated()), id: \.offset) { _, t in
                        Text(t).font(.system(size: 16, weight: .semibold, design: .rounded)).padding(.horizontal, 10).frame(minWidth: 34, minHeight: 32)
                            .background(.background, in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.22)))
                            .shadow(color: .black.opacity(0.25), radius: 0, y: 1.5)
                    }
                    if codes.isEmpty { Text("Click to record").foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: monitor == nil ? "record.circle" : "stop.circle.fill").font(.title3).foregroundStyle(.red)
            }
            .padding(10).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.red, lineWidth: monitor == nil ? 0 : 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Click, then press the shortcut").accessibilityLabel("Record shortcut, now \(HID.describe(codes))")
        HStack(spacing: 6) {
            ForEach(HID.modifiers, id: \.0) { m in
                Toggle(m.1, isOn: Binding(get: { codes.contains(m.0) }, set: { on in
                    let keep = HID.modifiers.map(\.0).filter { $0 == m.0 ? on : codes.contains($0) }
                    codes = keep + codes.filter { !HID.isModifier($0) }
                })).toggleStyle(.button)
            }
            Spacer()
            Picker("Key", selection: Binding(get: { codes.first { !HID.isModifier($0) } ?? 0 }, set: { k in
                codes = codes.filter(HID.isModifier) + (k == 0 ? [] : [k])
            })) {
                Text("No key").tag(0)
                ForEach(HID.keys) { Text($0.name).tag($0.code) }
            }.labelsHidden().fixedSize()
        }
        .onDisappear(perform: stop)
    }

    func record() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if let c = HID.codes(from: e) { codes = c }
            stop()
            return nil
        }
    }
    func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}
