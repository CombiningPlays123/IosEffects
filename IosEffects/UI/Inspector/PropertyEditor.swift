import SwiftUI

/// One animatable property: stopwatch, name, values and keyframe button.
struct PropertyEditor: View {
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
            if property.isPath {
                Button("Edit Path") { model.editPath(of: property, on: layer) }
                    .font(.callout)
                    .foregroundStyle(theme.accent.color)
                    .frame(minHeight: 34)
            } else if case .color = property.reference {
                colorPicker(at: time)
            } else {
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
            }
            if property.isAnimated(in: layer) { keyframeButton(at: time) }
        }
    }

    private func colorPicker(at time: Double) -> some View {
        let parts = property.values(in: layer, at: time)
        return ColorPicker(property.title, selection: Binding {
            RGBA(r: parts[0], g: parts[1], b: parts[2], a: 1).color
        } set: { color in
            let picked = RGBA(color)
            model.editLayer(layer.id, "Change \(property.title)", mergeKey: property.id) {
                property.modify(&$0) { $0.setComponents([picked.r, picked.g, picked.b, 1], at: time) }
            }
        }, supportsOpacity: false)
        .labelsHidden()
        .frame(minHeight: 34)
    }

    private var isScale: Bool { property.componentCount > 1 && (property.id == "scale" || property.id.hasSuffix(".scale")) }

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
