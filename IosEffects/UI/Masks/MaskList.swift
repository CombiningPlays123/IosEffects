import SwiftUI

/// The selected layer's masks and track matte.
struct MaskList: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(layer.masks) { MaskCard(model: model, layer: layer, mask: $0) }
            Menu {
                Button("Draw with Pen", systemImage: "pencil.tip") { draw(.pen) }
                Button("Draw Rectangle", systemImage: "rectangle.dashed") { draw(.rectangle) }
                Button("Draw Ellipse", systemImage: "circle.dashed") { draw(.ellipse) }
                Divider()
                Button("Centered Rectangle", systemImage: "rectangle") { model.addCenteredMask(.rectangle, to: layer.id) }
                Button("Centered Ellipse", systemImage: "circle") { model.addCenteredMask(.ellipse, to: layer.id) }
            } label: {
                AddLabel(title: "Add Mask")
            }
            if layer.content.supportsEffects { MattePicker(model: model, layer: layer) }
        }
    }

    private func draw(_ tool: DrawingSession.Tool) { model.startDrawing(tool, .mask(layerID: layer.id)) }
}

/// The wide button under a list of cards.
struct AddLabel: View {
    var title: String
    @Environment(\.theme) private var theme

    var body: some View {
        Label(title, systemImage: "plus")
            .font(.callout.weight(.medium))
            .foregroundStyle(theme.accent.color)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .contentShape(Rectangle())
    }
}

private struct MaskCard: View {
    var model: EditorModel
    var layer: Layer
    var mask: Mask

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Menu {
                    ForEach(LayerLabel.allCases) { label in
                        Button(label.title) { change("Mask Color") { $0.label = label } }
                    }
                } label: {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.color(for: mask.label))
                        .frame(width: 16, height: 16)
                        .frame(width: 30, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Outline color")
                TextField("Mask name", text: Binding { mask.name } set: { name in
                    change("Rename Mask", mergeKey: "mask-name") { $0.name = name }
                })
                .font(.callout.weight(.semibold))
                .foregroundStyle(theme.text.color)
                .onSubmit(model.endGesture)
                Picker("Mode", selection: Binding { mask.mode } set: { mode in change("Mask Mode") { $0.mode = mode } }) {
                    ForEach(MaskMode.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                menu
            }
            Toggle("Invert", isOn: Binding { mask.isInverted } set: { isOn in
                change("Invert Mask") { $0.isInverted = isOn }
            })
            .font(.callout)
            .foregroundStyle(theme.text.color)
            .padding(.leading, 34)
            ForEach(mask.parameters) { ParameterEditor(model: model, layer: layer, owner: mask, parameter: $0) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.background.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
        .opacity(mask.mode == .none ? 0.6 : 1)
    }

    private var menu: some View {
        Menu {
            Button("Move Up", systemImage: "arrow.up") { model.moveMask(mask.id, by: -1, on: layer.id) }
                .disabled(layer.masks.first?.id == mask.id)
            Button("Move Down", systemImage: "arrow.down") { model.moveMask(mask.id, by: 1, on: layer.id) }
                .disabled(layer.masks.last?.id == mask.id)
            Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicateMask(mask.id, on: layer.id) }
            Button("Remove", systemImage: "trash", role: .destructive) {
                model.editLayer(layer.id, "Remove Mask") { $0.masks.removeAll { $0.id == mask.id } }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 34, height: 36).contentShape(Rectangle())
        }
        .foregroundStyle(theme.secondaryText.color)
        .accessibilityLabel("\(mask.name) options")
    }

    private func change(_ name: String, mergeKey: String? = nil, _ body: @escaping (inout Mask) -> Void) {
        model.editLayer(layer.id, name, mergeKey: mergeKey) { $0.updateMask(mask.id, body) }
    }
}

private struct MattePicker: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Track Matte").font(.subheadline.weight(.semibold)).foregroundStyle(theme.secondaryText.color)
            row("Use layer", Binding { layer.matte?.layerID } set: { id in
                model.setMatte(id.map { TrackMatte(layerID: $0, kind: layer.matte?.kind ?? .alpha) }, of: layer.id)
            }) {
                Text("None").tag(UUID?.none)
                ForEach(model.composition.layers.filter { $0.id != layer.id && $0.content.isDrawable }) {
                    Text($0.name).tag(UUID?.some($0.id))
                }
            }
            if let matte = layer.matte {
                row("Show where it's", Binding { matte.kind } set: { kind in
                    model.setMatte(TrackMatte(layerID: matte.layerID, kind: kind), of: layer.id)
                }) {
                    ForEach(TrackMatte.Kind.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        .font(.callout)
        .foregroundStyle(theme.text.color)
    }

    private func row<Value: Hashable>(_ title: String, _ selection: Binding<Value>,
                                      @ViewBuilder options: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: selection, content: options).labelsHidden()
        }
    }
}
