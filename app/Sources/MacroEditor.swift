import SwiftUI

struct MacroEditor: View {
    @EnvironmentObject var store: Store
    @Binding var steps: [Action]
    @State private var open: UUID?

    var body: some View {
        ForEach($steps) { $step in
            let i = steps.firstIndex { $0.id == step.id } ?? 0
            HStack {
                Text("\(i + 1). \(step.summary(store.config.layers))").lineLimit(1)
                Spacer()
                Button { steps.swapAt(i, i - 1) } label: { Image(systemName: "chevron.up") }.disabled(i == 0).accessibilityLabel("Move up")
                Button { open = open == step.id ? nil : step.id } label: { Image(systemName: "pencil") }.accessibilityLabel("Edit step")
                Button { steps.removeAll { $0.id == step.id } } label: { Image(systemName: "trash") }.accessibilityLabel("Delete step")
            }.buttonStyle(.borderless)
            if open == step.id { ActionEditor(action: $step, isStep: true) }
        }
        Menu("Add step") {
            ForEach([Action.Kind.keys, .text, .app, .url, .file, .media, .mouse, .shortcut, .wait], id: \.self) { k in
                Button(k.title) { let a = Action.fresh(k); steps.append(a); open = a.id }
            }
        }
    }
}
