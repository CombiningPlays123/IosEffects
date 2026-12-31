import SwiftUI

/// Takes the place of the layer rows and shares their time scale.
struct GraphEditorPanel: View {
    var model: EditorModel
    var scale: TimelineScale
    var scroll: (Double) -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        if let layer = model.selectedLayer, let property = model.graphProperty {
            HStack(spacing: 0) {
                GraphSidebar(model: model, layer: layer, property: property)
                    .frame(width: TimelinePanel.headerWidth)
                GraphPlot(model: model, layer: layer, property: property, scale: scale, scroll: scroll)
                    // Drag state belongs to one property.
                    .id(PropertyReference(layerID: layer.id, propertyID: property.id))
            }
        } else {
            Text(model.selectedLayer == nil ? "Select a layer to see its graphs"
                 : "Tap a stopwatch in the inspector to animate a property")
                .font(.subheadline)
                .foregroundStyle(theme.secondaryText.color)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The layer's animated properties, and exact numbers for the selected keyframe's handles.
private struct GraphSidebar: View {
    var model: EditorModel
    var layer: Layer
    var property: LayerProperty

    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(layer.timelineProperties.filter { $0.isAnimated(in: layer) }) { option in
                    Button {
                        model.graphPropertyID = option.id
                        model.selectedKeyframes = []
                    } label: {
                        Text(option.title)
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundStyle(option.id == property.id ? theme.accent.color : theme.text.color)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                            .padding(.horizontal, 10)
                            .background(option.id == property.id ? theme.raisedPanel.color : theme.panel.color)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if let keyframe = selectedKeyframe {
                    VStack(alignment: .leading, spacing: 6) {
                        influence(keyframe, .incoming, "In")
                        influence(keyframe, .outgoing, "Out")
                    }
                    .padding(10)
                }
            }
        }
        .background(theme.panel.color)
    }

    private var selectedKeyframe: KeyframeSummary? {
        guard model.selectedKeyframes.count == 1, let selected = model.selectedKeyframes.first else { return nil }
        return property.keyframes(in: layer).first { $0.id == selected.keyframeID }
    }

    @ViewBuilder
    private func influence(_ keyframe: KeyframeSummary, _ side: KeyframeSide, _ title: String) -> some View {
        if keyframe.timing.interpolation(side) == .bezier {
            HStack {
                Text(title).font(.caption).foregroundStyle(theme.secondaryText.color)
                Spacer(minLength: 0)
                ScrubbableNumber(
                    title: "\(title) Influence", value: keyframe.timing.ease(side, component: 0).influence * 100,
                    unit: "%", step: 0.5,
                    onChange: { percent in
                        model.editLayer(layer.id, "Change Influence", mergeKey: "influence-\(title)") {
                            property.modify(&$0) { target in
                                for component in 0..<(target.isSpatial ? 1 : keyframe.values.count) {
                                    var ease = keyframe.timing.ease(side, component: component)
                                    ease.influence = percent / 100
                                    target.setHandle(ease, side: side, component: component, of: keyframe.id)
                                }
                            }
                        }
                    },
                    onEnd: model.endGesture)
            }
            .disabled(layer.isLocked)
        }
    }
}
