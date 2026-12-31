import SwiftUI

struct LayerMenu: View {
    var model: EditorModel
    var layer: Layer

    var body: some View {
        if case .precomp(let id) = layer.content {
            Button("Open Composition", systemImage: "arrow.down.right.square") { model.openComposition(id) }
        }
        Button(layer.isSolo ? "Unsolo" : "Solo", systemImage: "s.circle") {
            model.editLayer(layer.id, "Solo Layer") { $0.isSolo.toggle() }
        }
        Button(layer.isLocked ? "Unlock" : "Lock", systemImage: layer.isLocked ? "lock.open" : "lock") {
            model.editLayer(layer.id, "Lock Layer") { $0.isLocked.toggle() }
        }
        Section {
            Button("Move Up", systemImage: "arrow.up") { model.edit("Reorder Layer") { $0.moveLayer(layer.id, by: -1) } }
            Button("Move Down", systemImage: "arrow.down") { model.edit("Reorder Layer") { $0.moveLayer(layer.id, by: 1) } }
        }
        Section {
            Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicateLayer(layer.id) }
            Button("Split at Playhead", systemImage: "scissors") { model.splitLayer(layer.id) }
            Button("Pre-compose", systemImage: "square.stack.3d.up") { model.precompose(layer.id) }
            Button("Delete", systemImage: "trash", role: .destructive) { model.deleteLayer(layer.id) }
                .disabled(layer.isLocked)
        }
    }
}
