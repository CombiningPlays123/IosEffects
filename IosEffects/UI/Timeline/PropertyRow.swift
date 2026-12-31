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
    @State private var compositionAtStart: Composition?
    @State private var offsetAtStart = 0.0

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                StopwatchButton(model: model, layer: layer, property: property)
                Button { model.selectAllKeyframes(of: property, in: layer) } label: {
                    HStack(spacing: 3) {
                        Text(property.title).lineLimit(1)
                        if property.read(layer).expression?.isEnabled == true { Text("ƒ").bold() }
                        Spacer(minLength: 0)
                    }
                    .font(.caption2)
                    .foregroundStyle(theme.secondaryText.color)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Selects every keyframe")
            }
            .padding(.leading, 18)
            .frame(width: TimelinePanel.headerWidth)
            keyframes.clipped()
        }
        .frame(height: Self.height)
        .background(theme.background.color)
    }

    private var keyframes: some View {
        ZStack {
            theme.timeline.color
            Canvas { context, size in
                for keyframe in property.keyframes(in: layer) {
                    let center = CGPoint(x: scale.x(at: keyframe.time + layer.startTime), y: size.height / 2)
                    let shape = KeyframeShape.path(for: keyframe.timing, center: center, radius: 6)
                    let isSelected = model.selectedKeyframes.contains(reference(to: keyframe))
                    context.fill(shape, with: .color(isSelected ? theme.accent.color : theme.keyframe.color))
                    if isSelected { context.stroke(shape, with: .color(theme.text.color), lineWidth: 1.5) }
                }
            }
            TouchSurface(isHorizontalOnly: true, onTap: tap, onPan: pan)
        }
    }

    private func reference(to keyframe: KeyframeSummary) -> KeyframeReference {
        KeyframeReference(layerID: layer.id, propertyID: property.id, keyframeID: keyframe.id)
    }

    private func keyframe(near x: Double) -> KeyframeSummary? {
        property.keyframes(in: layer)
            .map { ($0, abs(scale.x(at: $0.time + layer.startTime) - x)) }
            .filter { $0.1 < 18 }
            .min { $0.1 < $1.1 }?.0
    }

    /// Tapping a keyframe selects it and jumps to it.
    private func tap(at point: CGPoint) {
        model.selectedLayerID = layer.id
        guard let keyframe = keyframe(near: point.x) else {
            if !model.isMultiSelecting { model.selectedKeyframes = [] }
            return
        }
        model.select(reference(to: keyframe))
        guard !model.isMultiSelecting else { return }
        model.stop()
        model.seek(to: keyframe.time + layer.startTime)
    }

    private func pan(_ gesture: PanGesture) {
        if gesture.phase == .began {
            offsetAtStart = scale.offset
            compositionAtStart = nil
            if !layer.isLocked, let keyframe = keyframe(near: gesture.start.x) {
                let reference = reference(to: keyframe)
                if !model.selectedKeyframes.contains(reference) { model.select(reference) }
                compositionAtStart = model.composition
            }
        }
        if let original = compositionAtStart {
            model.moveSelectedKeyframes(from: original,
                                        by: model.snap(scale.duration(of: gesture.translation.width)))
        } else {
            var moved = scale
            moved.scroll(to: offsetAtStart - gesture.translation.width)
            scroll(moved.offset)
        }
        if gesture.phase == .ended {
            compositionAtStart = nil
            model.endGesture()
        }
    }
}

/// Keyframe icons show how each side moves: diamond for linear, hourglass for eased, square for hold.
enum KeyframeShape {
    static func path(for timing: KeyframeTiming, center: CGPoint, radius: Double) -> Path {
        func points(_ list: [(Double, Double)]) -> [CGPoint] {
            list.map { CGPoint(x: center.x + $0.0 * radius, y: center.y + $0.1 * radius) }
        }
        var path = Path()
        // Left half, bottom to top, then right half, top to bottom.
        path.addLines(points(half(timing.interpolationIn).map { (-$0.0, -$0.1) }
                             + half(timing.interpolationOut)))
        path.closeSubpath()
        return path
    }

    private static func half(_ interpolation: KeyframeInterpolation) -> [(Double, Double)] {
        switch interpolation {
        case .linear: [(0, -1), (1, 0), (0, 1)]
        case .bezier: [(0, -1), (0.9, -1), (0.35, 0), (0.9, 1), (0, 1)]
        case .hold: [(0, -0.85), (0.85, -0.85), (0.85, 0.85), (0, 0.85)]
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
                let time = $0.layerTime(at: model.time)
                property.modify(&$0) { $0.setAnimated(!isAnimated, at: time) }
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
