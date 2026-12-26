import SwiftUI

/// Ready-made actions people can drop onto a key.
struct Idea: Identifiable {
    let group: String, name: String, action: Action
    var id: String { group + name }

    static let all: [Idea] = {
        let ctl = HID.control, opt = HID.option, sh = HID.shift, cmd = HID.command
        func k(_ key: String, _ mods: Int...) -> Action {
            Action(type: "keys", codes: mods + [HID.keys.first { $0.name == key }!.code])
        }
        func group(_ g: String, _ items: [(String, Action)]) -> [Idea] { items.map { Idea(group: g, name: $0.0, action: $0.1) } }
        return [group("Mac", [
            ("Spotlight", k("Space", cmd)), ("Mission Control", k("↑", ctl)), ("App windows", k("↓", ctl)),
            ("Next desktop", k("→", ctl)), ("Previous desktop", k("←", ctl)), ("Switch app", k("Tab", cmd)),
            ("Next window", k("`", cmd)), ("Hide app", k("H", cmd)), ("Minimize", k("M", cmd)), ("Close window", k("W", cmd)),
            ("Quit app", k("Q", cmd)), ("Force Quit menu", k("Esc", opt, cmd)), ("Full screen", k("F", ctl, cmd)),
            ("Lock screen", k("Q", ctl, cmd)), ("Emoji picker", k("Space", ctl, cmd)), ("App settings", k(",", cmd)),
        ]), group("Music mode", [("Music mode", Action(type: "music"))] + ["808", "neon", "keys", "guitar", "arcade"].map { ("Play " + Kit.named($0).name, Action(type: "music", name: $0)) }), group("Screenshots", [
            ("Whole screen", k("3", sh, cmd)), ("Pick an area", k("4", sh, cmd)), ("Record screen", k("5", sh, cmd)),
            ("Copy an area", k("4", ctl, sh, cmd)),
        ]), group("Editing", [
            ("Copy", k("C", cmd)), ("Cut", k("X", cmd)), ("Paste", k("V", cmd)), ("Paste plain text", k("V", opt, sh, cmd)),
            ("Undo", k("Z", cmd)), ("Redo", k("Z", sh, cmd)), ("Select all", k("A", cmd)), ("Find", k("F", cmd)), ("Save", k("S", cmd)),
            ("Bold", k("B", cmd)), ("Italic", k("I", cmd)), ("Print", k("P", cmd)),
        ]), group("Browser", [
            ("New tab", k("T", cmd)), ("Reopen closed tab", k("T", sh, cmd)), ("Private window", k("N", sh, cmd)),
            ("Next tab", k("Tab", ctl)), ("Previous tab", k("Tab", ctl, sh)), ("Address bar", k("L", cmd)),
            ("Reload", k("R", cmd)), ("Back", k("[", cmd)), ("Forward", k("]", cmd)), ("Developer tools", k("I", opt, cmd)),
            ("Zoom in", k("=", cmd)), ("Zoom out", k("-", cmd)),
        ]), group("VS Code", [
            ("Command palette", k("P", sh, cmd)), ("Open file by name", k("P", cmd)), ("Terminal", k("`", ctl)),
            ("Comment line", k("/", cmd)), ("Format file", k("F", sh, opt)), ("Start debugging", k("F5")),
            ("Go to definition", k("F12")), ("Search everywhere", k("F", sh, cmd)), ("Rename symbol", k("F2")), ("Toggle sidebar", k("B", cmd)),
        ]), group("Blender", [
            ("Render image", k("F12")), ("Search", k("F3")), ("Edit mode", k("Tab")), ("Move", k("G")), ("Rotate", k("R")), ("Scale", k("S")),
            ("Duplicate", k("D", sh)), ("X-ray", k("Z", opt)),
        ]), group("KiCad PCB", [
            ("Route track", k("X")), ("Place via", k("V")), ("Route differential pair", k("6")), ("Next track width", k("W")), ("Rotate", k("R")),
            ("Flip to other side", k("F")), ("Fill all zones", k("B")), ("Properties", k("E")),
        ]), group("Xcode", [
            ("Run", k("R", cmd)), ("Stop", k(".", cmd)), ("Build", k("B", cmd)), ("Test", k("U", cmd)), ("Clean build", k("K", sh, cmd)),
        ]), group("Mouse", HID.mouse.map { ($0.name, Action(type: "mouse", code: $0.code)) }), group("Media", HID.media.map { ($0.name, Action(type: "media", code: $0.code)) })].flatMap { $0 }
    }()
}

struct IdeaPicker: View {
    let choose: (Idea) -> Void
    @State private var search = ""
    var body: some View {
        let found = search.isEmpty ? Idea.all : Idea.all.filter { ($0.group + " " + $0.name).localizedCaseInsensitiveContains(search) }
        VStack(spacing: 0) {
            TextField("Search ready-made actions", text: $search).textFieldStyle(.roundedBorder).padding(10)
                .onSubmit { if let f = found.first { choose(f) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(found) { i in
                        if i.id == found.first(where: { $0.group == i.group })?.id {
                            Text(i.group).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 2)
                        }
                        IdeaRow(idea: i) { choose(i) }
                    }
                }.padding(.horizontal, 8).padding(.bottom, 8)
            }
            if found.isEmpty { Text("Nothing matches").foregroundStyle(.secondary).padding() }
        }.frame(width: 310, height: 420)
    }
}

private struct IdeaRow: View {
    let idea: Idea, pick: () -> Void
    @State private var hover = false
    init(idea: Idea, pick: @escaping () -> Void) { self.idea = idea; self.pick = pick }
    var body: some View {
        Button(action: pick) {
            HStack { Text(idea.name); Spacer(); ActionIcon(action: idea.action, size: 15).foregroundStyle(.secondary) }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(.primary.opacity(hover ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
