import SwiftUI

struct InspectorView: View {
    var model: EditorModel

    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            if let layer = model.selectedLayer {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("Layer name", text: Binding { layer.name } set: { name in
                        model.editLayer(layer.id, "Rename Layer", mergeKey: "rename") { $0.name = name }
                    })
                    .font(.headline)
                    .foregroundStyle(theme.text.color)
                    .onSubmit(model.endGesture)

                    section("Transform") {
                        ForEach(layer.properties) { PropertyEditor(model: model, layer: layer, property: $0) }
                    }
                    ContentEditor(model: model, layer: layer)
                    section("Layer") { LayerOptions(model: model, layer: layer) }
                }
                .padding(16)
                .padding(.top, 8)
                .disabled(layer.isLocked)
                // Editing state must not carry over when another layer is selected.
                .id(layer.id)
            }
        }
        .tint(theme.accent.color)
        .sheet(item: Binding { model.expressionTarget } set: { model.expressionTarget = $0 }) { target in
            ExpressionEditor(model: model, target: target)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(theme.secondaryText.color)
            content()
        }
    }
}

private struct PropertyEditor: View {
    var model: EditorModel
    var layer: Layer
    var property: LayerProperty

    @Environment(\.theme) private var theme

    var body: some View {
        let time = layer.layerTime(at: model.time)
        HStack(spacing: 6) {
            StopwatchButton(model: model, layer: layer, property: property)
            PropertyMenu(model: model, layer: layer, property: property)
            Spacer(minLength: 0)
            if isScale { linkButton }
            ForEach(Array(property.values(in: layer, at: time).enumerated()), id: \.offset) { index, value in
                ScrubbableNumber(
                    title: property.title, value: value, unit: property.unit, step: property.scrubStep,
                    onChange: { number in
                        model.editLayer(layer.id, "Change \(property.title)", mergeKey: "\(property.id)-\(index)") {
                            property.setValue(number, component: index, in: &$0, at: time,
                                              proportional: isScale && model.linksScale)
                        }
                    },
                    onEnd: model.endGesture)
            }
            if property.isAnimated(in: layer) { keyframeButton(at: time) }
        }
    }

    private var isScale: Bool { property.id == "scale" }

    private var linkButton: some View {
        Button { model.linksScale.toggle() } label: {
            Image(systemName: "link")
                .font(.footnote)
                .foregroundStyle(model.linksScale ? theme.accent.color : theme.secondaryText.color)
                .frame(width: 28, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Keep proportions")
        .accessibilityAddTraits(model.linksScale ? .isSelected : [])
    }

    private func keyframeButton(at time: Double) -> some View {
        let hasKeyframe = property.keyframes(in: layer).contains { abs($0.time - time) < 0.0005 }
        return Button {
            model.editLayer(layer.id, hasKeyframe ? "Remove Keyframe" : "Add Keyframe") {
                property.modify(&$0) { $0.toggleKeyframe(at: time) }
            }
        } label: {
            Image(systemName: hasKeyframe ? "diamond.fill" : "diamond")
                .foregroundStyle(theme.keyframe.color)
                .frame(width: 30, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hasKeyframe ? "Remove keyframe" : "Add keyframe")
    }
}
