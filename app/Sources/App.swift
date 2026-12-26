import SwiftUI

@main
struct MacroPadApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject private var store = Store.shared
    @StateObject private var music = Music.shared

    var body: some Scene {
        Window("Macro Pad", id: "main") { MainView().environmentObject(store) }
            .defaultSize(width: 1100, height: 780)
            .commands {
                CommandGroup(replacing: .undoRedo) {
                    Button("Undo") { store.undo() }.keyboardShortcut("z").disabled(store.undoStack.isEmpty)
                }
                CommandGroup(replacing: .saveItem) {
                    Button("Save Now") { store.save() }.keyboardShortcut("s").disabled(!store.connected || !store.dirty)
                }
            }
        MenuBarExtra("Macro Pad", systemImage: music.on ? "music.note" : store.connected ? "square.grid.3x3.fill" : "square.grid.3x3") { MenuItems().environmentObject(store) }
    }
}

struct MenuItems: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var music = Music.shared
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Text(music.on ? "Music mode is on, shortcuts are paused" : !store.connected ? "Pad not connected" : store.instant ? "Pad connected, keys open instantly" : "Pad connected")
        Button("Edit Pad…") { openWindow(id: "main"); NSApp.activate() }
        Toggle("Music Mode", isOn: $music.on)
        Picker("Sound", selection: $music.kitID) { ForEach(Kit.all) { Text($0.name).tag($0.id) } }
        Divider()
        Button("Quit Macro Pad") { NSApp.terminate(nil) }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        Store.shared.start()
        Store.shared.keepLoginSetting()
        if let i = Int(ProcessInfo.processInfo.environment["MACROPAD_SELECT"] ?? "") { Store.shared.selected = i }
        // Started at login: go straight to the menu bar.
        if NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            DispatchQueue.main.async { NSApp.windows.first { $0.title == "Macro Pad" }?.close() }
        }
        // Development aid: MACROPAD_SELFTEST=1 changes a colour and adds a layer on the real pad, waits for each save, and puts it back.
        if ProcessInfo.processInfo.environment["MACROPAD_SELFTEST"] != nil {
            let st = Store.shared
            func report(_ t: String) { print(t, "| connected", st.connected, "loaded", st.loaded, "save", st.saveState, "dirty", st.dirty, "instant", st.instant, st.problem ?? st.note); fflush(stdout) }
            func after(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
            after(3) {
                report("start"); let old = st.config.layers[0].keys[0].color, shown = st.layer
                st.config.layers[0].keys[0].color = "#123456"
                after(6) {
                    report("changed"); print("on drive:", (try? String(contentsOfFile: "/Volumes/CIRCUITPY/config.json", encoding: .utf8))?.contains("#123456") ?? false)
                    st.config.layers[0].keys[0].color = old
                    after(5) {
                        report("restored")
                        let mine = st.config.json, was = st.config.layers.count
                        st.addLayer()
                        after(3) {
                            report("layer added: showing \(st.layer + 1) of \(st.config.layers.count), expected \(was + 1) of \(was + 1)")
                            st.deleteLayer(st.layer)
                            st.layer = shown
                            after(4) { report("layer removed: back as before \(st.config.json == mine), showing layer \(st.layer + 1)"); exit(0) }
                        }
                    }
                }
            }
        }
        // Development aid: MACROPAD_MUSICTEST=1 (with MACROPAD_MUSIC=neon,shockwave,house) runs every light show on the real pad, silently.
        if ProcessInfo.processInfo.environment["MACROPAD_MUSICTEST"] != nil {
            let st = Store.shared, music = Music.shared
            var beats = 0, notes: Set<String> = [], n = 0
            let send = music.send
            music.send = { if $0["cmd"] as? String == "beat" { beats += 1 }; send($0) }
            music.arp = true
            Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
                if !st.note.isEmpty { notes.insert(st.note) }
                print("\(music.showID) + \(music.kitID): connected \(st.connected), pad answers \(st.instant), sound block \(music.player.core.news().frames) frames, beats \(beats) \(music.trouble)"); fflush(stdout)
                n += 1
                if n < LightShow.all.count { music.showID = LightShow.all[n].id; music.next() }
                else if n == LightShow.all.count { music.on = false }
                else { print("after: music \(music.on), pad answers \(st.instant), saved \(!st.dirty), messages \(notes)"); exit(0) }
            }
        }
        // Development aid: MACROPAD_MUSIC=808,disco,house turns music mode on, silently, and plays a few keys. MACROPAD_SIZE=1100x1300 sets the window.
        if let m = ProcessInfo.processInfo.environment["MACROPAD_MUSIC"]?.split(separator: ",").map(String.init), m.count == 3 {
            let music = Music.shared
            music.volume = 0; music.on = true; music.kitID = m[0]; music.showID = m[1]; music.beatID = m[2]
            var n = 0
            Timer.scheduledTimer(withTimeInterval: 0.23, repeats: true) { _ in
                let k = [9, 2, 4, 15, 6, 12, 1][n % 7]; n += 1
                music.click(k, down: true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { music.click(k, down: false) }
            }
        }
        if let s = ProcessInfo.processInfo.environment["MACROPAD_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), s.count == 2 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.windows.first { $0.title == "Macro Pad" }?.setFrame(NSRect(x: 40, y: 40, width: s[0], height: s[1]), display: true) }
        }
        // Development aid: MACROPAD_SNAPSHOT=file.png saves a picture of the window, then quits.
        if let path = ProcessInfo.processInfo.environment["MACROPAD_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                let shot = Process()
                shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                if let w = NSApp.windows.first(where: { $0.title == "Macro Pad" && $0.contentView != nil }) {
                    shot.arguments = ["-x", "-o", "-l\(w.windowNumber)", path + ".screen.png"]
                    try? shot.run(); shot.waitUntilExit()
                }
                if let v = NSApp.windows.first(where: { $0.title == "Macro Pad" && $0.contentView != nil })?.contentView?.superview,
                   let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                print("connected:", Store.shared.connected, "dirty:", Store.shared.dirty, "note:", Store.shared.note, "opens at login:", Store.shared.opensAtLogin, "Mac silent:", SoundPlayer.macIsSilent)
                exit(0)
            }
        }
    }

    // Closing the window leaves the app in the menu bar so keys stay instant.
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        guard Store.shared.dirty else { return .terminateNow }
        let q = NSAlert()
        q.messageText = "Your latest changes aren't saved to the pad yet."
        q.informativeText = Store.shared.connected ? "Saving takes a second or two." : "Plug the pad in and they'll save by themselves."
        q.addButton(withTitle: "Keep Open")
        q.addButton(withTitle: "Quit Without Saving")
        if Store.shared.connected { Store.shared.save() }
        return q.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
}
