import SwiftUI

/// A twirled-down property with its keyframes.
struct PropertyRow: View {
    static let height = 30.0

    var model: EditorModel
    var layer: Layer
    var property: LayerProperty
    var scale: TimelineScale
    var scroll: (Double) -> Void

    @Environment(\.theme) private var theme
    @State private var draggedKeyframe: (id: UUID, time: Double)?
    @State private var offsetAtStart = 0.0

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                StopwatchButton(model: model, layer: layer, property: property)
                Text(property.title)
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText.color)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 18)
            .frame(width: TimelinePanel.headerWidth)
            keyframes.clipped()
        }
        .frame(height: Self.height)
        .background(theme.background.color)
    }

    private var keyframes: some View {
        let layerTime = layer.layerTime(at: model.time)
        return ZStack {
            theme.timeline.color
            Canvas { context, size in
                for keyframe in property.keyframes(in: layer) {
                    let center = CGPoint(x: scale.x(at: keyframe.time + layer.startTime), y: size.height / 2)
                    let isCurrent = abs(keyframe.time - layerTime) < model.frameDuration / 2
                    let radius = 6.0
                    var diamond = Path()
                    diamond.addLines([CGPoint(x: center.x, y: center.y - radius),
                                      CGPoint(x: center.x + radius, y: center.y),
                                      CGPoint(x: center.x, y: center.y + radius),
                                      CGPoint(x: center.x - radius, y: center.y)])
                    diamond.closeSubpath()
                    context.fill(diamond, with: .color(theme.keyframe.color))
                    if isCurrent { context.stroke(diamond, with: .color(theme.text.color), lineWidth: 1.5) }
                }
            }
            TouchSurface(isHorizontalOnly: true, onTap: tap, onPan: pan)
        }
    }

    private func keyframe(near x: Double) -> (id: UUID, time: Double)? {
        property.keyframes(in: layer)
            .map { ($0, abs(scale.x(at: $0.time + layer.startTime) - x)) }
            .filter { $0.1 < 18 }
            .min { $0.1 < $1.1 }?.0
    }

    /// Tapping a keyframe jumps to it.
    private func tap(at point: CGPoint) {
        model.selectedLayerID = layer.id
        guard let keyframe = keyframe(near: point.x) else { return }
        model.stop()
        model.seek(to: keyframe.time + layer.startTime)
    }

    private func pan(_ gesture: PanGesture) {
        if gesture.phase == .began {
            draggedKeyframe = layer.isLocked ? nil : keyframe(near: gesture.start.x)
            offsetAtStart = scale.offset
        }
        if let dragged = draggedKeyframe {
            let moved = dragged.time + layer.startTime + scale.duration(of: gesture.translation.width)
            let target = model.snap(moved) - layer.startTime
            // Landing on another keyframe would replace it, so stop short of it instead.
            let isTaken = property.keyframes(in: layer).contains {
                $0.id != dragged.id && abs($0.time - target) < model.frameDuration / 2
            }
            if !isTaken {
                model.editLayer(layer.id, "Move Keyframe", mergeKey: "keyframe") {
                    property.moveKeyframe(dragged.id, to: target, in: &$0)
                }
            }
        } else {
            var moved = scale
            moved.scroll(to: offsetAtStart - gesture.translation.width)
            scroll(moved.offset)
        }
        if gesture.phase == .ended {
            draggedKeyframe = nil
            model.endGesture()
        }
    }
}

/// Turns keyframing on or off for one property.
struct StopwatchButton: View {
    var model: EditorModel
    var layer: Layer
    var property: LayerProperty

    @Environment(\.theme) private var theme

    var body: some View {
        let isAnimated = property.isAnimated(in: layer)
        Button {
            model.editLayer(layer.id, isAnimated ? "Remove Animation" : "Animate \(property.title)") {
                property.setAnimated(!isAnimated, in: &$0, at: $0.layerTime(at: model.time))
            }
        } label: {
            Image(systemName: isAnimated ? "stopwatch.fill" : "stopwatch")
                .font(.system(size: 13))
                .foregroundStyle(isAnimated ? theme.keyframe.color : theme.secondaryText.color)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(layer.isLocked)
        .accessibilityLabel("Animate \(property.title)")
        .accessibilityValue(isAnimated ? "On" : "Off")
    }
}
