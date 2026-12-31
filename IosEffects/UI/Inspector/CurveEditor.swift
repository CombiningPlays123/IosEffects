import SwiftUI

/// Tap to add a point, drag to move it, tap it again to remove it.
struct CurveEditor: View {
    var model: EditorModel
    var layer: Layer
    var effect: EffectInstance
    var parameters: [EffectParameter]

    @Environment(\.theme) private var theme
    @State private var selected = 0
    @State private var dragged: Int?
    @State private var pointsAtStart: [Vec2] = []

    private let side = 220.0

    private var parameter: EffectParameter { parameters[min(selected, parameters.count - 1)] }
    private var points: [Vec2] {
        if case .curve(let points) = effect.value(parameter.id) { points } else { [] }
    }

    private var color: Color {
        switch parameter.id {
        case "red": theme.color(for: .red)
        case "green": theme.color(for: .green)
        case "blue": theme.color(for: .blue)
        default: theme.text.color
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("Channel", selection: $selected) {
                ForEach(Array(parameters.enumerated()), id: \.offset) { Text($0.element.title).tag($0.offset) }
            }
            .pickerStyle(.segmented)
            Canvas { context, size in
                var grid = Path()
                for step in 1..<4 {
                    let position = Double(step) / 4 * side
                    grid.move(to: CGPoint(x: position, y: 0))
                    grid.addLine(to: CGPoint(x: position, y: side))
                    grid.move(to: CGPoint(x: 0, y: position))
                    grid.addLine(to: CGPoint(x: side, y: position))
                }
                context.stroke(grid, with: .color(theme.border.color), lineWidth: 1)
                let spline = CurveSpline(points)
                var line = Path()
                line.addLines((0...110).map { step in
                    let x = Double(step) / 110
                    return place(Vec2(x: x, y: spline.value(at: x)))
                })
                context.stroke(line, with: .color(color), lineWidth: 2)
                for point in points {
                    let center = place(point)
                    let dot = Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
                    context.fill(dot, with: .color(color))
                    context.stroke(dot, with: .color(theme.background.color), lineWidth: 1.5)
                }
            }
            .frame(width: side, height: side)
            .background(theme.timeline.color)
            .overlay { TouchSurface(onTap: tap, onPan: pan) }
            .accessibilityLabel("\(parameter.title) curve")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func place(_ point: Vec2) -> CGPoint { CGPoint(x: point.x * side, y: (1 - point.y) * side) }

    private func value(at point: CGPoint) -> Vec2 {
        Vec2(x: (point.x / side).clamped(to: 0...1), y: (1 - point.y / side).clamped(to: 0...1))
    }

    private func index(near point: CGPoint) -> Int? {
        points.indices
            .map { ($0, hypot(place(points[$0]).x - point.x, place(points[$0]).y - point.y)) }
            .filter { $0.1 < 26 }
            .min { $0.1 < $1.1 }?.0
    }

    private func set(_ points: [Vec2], mergeKey: String? = nil) {
        model.setEffectValue(.curve(points), for: EffectParameterKey(effectID: effect.id, parameterID: parameter.id),
                             on: layer.id, mergeKey: mergeKey)
    }

    private func tap(at point: CGPoint) {
        var changed = points
        if let index = index(near: point) {
            // The curve always keeps its two ends.
            guard index > 0, index < changed.count - 1 else { return }
            changed.remove(at: index)
        } else {
            changed.append(value(at: point))
            changed.sort { $0.x < $1.x }
        }
        set(changed)
    }

    private func pan(_ gesture: PanGesture) {
        if gesture.phase == .began {
            dragged = index(near: gesture.start)
            pointsAtStart = points
        }
        if let dragged, pointsAtStart.indices.contains(dragged) {
            let start = place(pointsAtStart[dragged])
            var moved = value(at: CGPoint(x: start.x + gesture.translation.width,
                                          y: start.y + gesture.translation.height))
            // Points keep their order.
            let low = dragged > 0 ? pointsAtStart[dragged - 1].x + 0.01 : 0
            let high = dragged < pointsAtStart.count - 1 ? pointsAtStart[dragged + 1].x - 0.01 : 1
            moved.x = moved.x.clamped(to: min(low, high)...max(low, high))
            var changed = pointsAtStart
            changed[dragged] = moved
            set(changed, mergeKey: "curve")
        }
        if gesture.phase == .ended {
            dragged = nil
            model.endGesture()
        }
    }
}
