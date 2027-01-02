import SwiftUI

/// What a shape layer is made of, topmost first.
struct ShapeList: View {
    var model: EditorModel
    var layer: Layer

    @State private var collapsed: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { row in
                ShapeCard(model: model, layer: layer, item: row.item, isCollapsed: collapsed.contains(row.id)) {
                    if collapsed.remove(row.id) == nil { collapsed.insert(row.id) }
                }
                .padding(.leading, Double(min(row.depth, 3)) * 12)
            }
            ShapeAddMenu(model: model, layer: layer, groupID: nil) { AddLabel(title: "Add to Shape") }
        }
    }

    private struct Row: Identifiable {
        var item: ShapeItem
        var depth: Int
        var id: UUID { item.id }
    }

    /// Groups and what's inside the open ones, as one flat list.
    private var rows: [Row] {
        func list(_ items: [ShapeItem], _ depth: Int) -> [Row] {
            items.flatMap { item in
                [Row(item: item, depth: depth)] + (collapsed.contains(item.id) ? [] : list(item.items, depth + 1))
            }
        }
        return list(layer.shapes ?? [], 0)
    }
}

struct ShapeAddMenu<Content: View>: View {
    var model: EditorModel
    var layer: Layer
    /// Where new items go. `nil` is the layer itself.
    var groupID: UUID?
    @ViewBuilder var label: () -> Content

    var body: some View {
        Menu {
            Section("Shapes") {
                item(.rectangle)
                item(.ellipse)
                item(.star)
                item(.group)
                Button("Draw Path", systemImage: "pencil.tip") { model.startDrawing(.pen, .shape(layerID: layer.id)) }
            }
            Section("Paint") { ForEach(ShapeItem.Kind.paints) { item($0) } }
            Section("Change Paths") { ForEach(ShapeItem.Kind.operators) { item($0) } }
        } label: {
            label()
        }
    }

    private func item(_ kind: ShapeItem.Kind) -> some View {
        Button(kind.title, systemImage: kind.symbolName) {
            model.addShape(ShapeItem(kind), to: layer.id, in: groupID)
        }
    }
}

private struct ShapeCard: View {
    var model: EditorModel
    var layer: Layer
    var item: ShapeItem
    var isCollapsed: Bool
    var toggleCollapsed: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if !isCollapsed {
                ForEach(item.parameters) { ParameterEditor(model: model, layer: layer, owner: item, parameter: $0) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.background.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .opacity(item.isEnabled ? 1 : 0.6)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                model.editShapes(of: layer.id, "Toggle \(item.name)") { $0.update(item.id) { $0.isEnabled.toggle() } }
            } label: {
                Image(systemName: item.kind.symbolName)
                    .font(.footnote)
                    .foregroundStyle(item.isEnabled ? theme.accent.color : theme.secondaryText.color)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Use \(item.name)")
            .accessibilityAddTraits(item.isEnabled ? .isSelected : [])
            Button(action: toggleCollapsed) {
                HStack {
                    Text(item.name).font(.callout.weight(.semibold)).foregroundStyle(theme.text.color)
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            if item.kind == .group {
                ShapeAddMenu(model: model, layer: layer, groupID: item.id) {
                    Image(systemName: "plus").frame(width: 34, height: 36).contentShape(Rectangle())
                }
                .accessibilityLabel("Add to \(item.name)")
            }
            Menu {
                Button("Move Up", systemImage: "arrow.up") { model.moveShape(item.id, by: -1, on: layer.id) }
                Button("Move Down", systemImage: "arrow.down") { model.moveShape(item.id, by: 1, on: layer.id) }
                Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicateShape(item.id, on: layer.id) }
                Button("Remove", systemImage: "trash", role: .destructive) { model.removeShape(item.id, from: layer.id) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 34, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("\(item.name) options")
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.secondaryText.color)
    }
}
