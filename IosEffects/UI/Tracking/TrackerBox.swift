import SwiftUI

/// The tracking box in viewer points.
struct TrackerBox {
    enum Grab { case move, resize }

    let inner: [CGPoint]
    let outer: [CGPoint]
    let center: CGPoint

    @MainActor
    init?(_ session: TrackingSession, model: EditorModel, transform: ViewerTransform) {
        guard let layer = model.composition.layer(session.layerID) else { return nil }
        let plane = PlaneProjection(model.geometry.screenMatrix(for: layer))
        func corners(_ box: CGRect) -> [CGPoint] {
            [(box.minX, box.minY), (box.maxX, box.minY), (box.maxX, box.maxY), (box.minX, box.maxY)].compactMap {
                plane.toComposition(SIMD2(Double($0.0), Double($0.1))).map(transform.toView)
            }
        }
        inner = corners(session.box)
        outer = corners(session.box.insetBy(dx: -session.reach, dy: -session.reach))
        guard inner.count == 4, outer.count == 4,
              let center = plane.toComposition(SIMD2(session.center.x, session.center.y)).map(transform.toView)
        else { return nil }
        self.center = center
    }

    /// The bottom right corner resizes. Anywhere else moves, so a finger doesn't have to cover the spot.
    func grab(at touch: CGPoint) -> Grab {
        hypot(inner[2].x - touch.x, inner[2].y - touch.y) < 22 ? .resize : .move
    }

    func draw(in context: inout GraphicsContext, theme: Theme) {
        func outline(_ points: [CGPoint]) -> Path {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        let color = GraphicsContext.Shading.color(theme.keyframe.color)
        context.stroke(outline(outer), with: color, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        context.stroke(outline(inner), with: color, lineWidth: 2)
        var cross = Path()
        cross.move(to: CGPoint(x: center.x - 6, y: center.y))
        cross.addLine(to: CGPoint(x: center.x + 6, y: center.y))
        cross.move(to: CGPoint(x: center.x, y: center.y - 6))
        cross.addLine(to: CGPoint(x: center.x, y: center.y + 6))
        context.stroke(cross, with: color, lineWidth: 1.5)
        let handle = CGRect(x: inner[2].x - 6, y: inner[2].y - 6, width: 12, height: 12)
        context.fill(Path(ellipseIn: handle), with: color)
    }
}

/// Moves and resizes the tracking box.
@MainActor
struct TrackerTouch {
    private var grab: TrackerBox.Grab?
    private var original: TrackingSession?
    private var start = SIMD2<Double>.zero

    mutating func pan(_ gesture: PanGesture, _ model: EditorModel, _ transform: ViewerTransform) {
        guard model.trackingProgress == nil, let session = model.trackingSession,
              let layer = model.composition.layer(session.layerID),
              let point = PlaneProjection(model.geometry.screenMatrix(for: layer))
                .toPlane(transform.toComposition(gesture.location)) else { return }
        if gesture.phase == .began {
            grab = TrackerBox(session, model: model, transform: transform)?.grab(at: gesture.start)
            original = session
            start = PlaneProjection(model.geometry.screenMatrix(for: layer))
                .toPlane(transform.toComposition(gesture.start)) ?? point
        }
        guard let original, let grab, let footage = layer.footage else { return }
        let moved = point - start
        var next = original
        switch grab {
        case .move:
            next.center.x = (original.center.x + moved.x).clamped(to: 0...Double(footage.width))
            next.center.y = (original.center.y + moved.y).clamped(to: 0...Double(footage.height))
        case .resize:
            next.size.x = (original.size.x + 2 * moved.x).clamped(to: 16...Double(footage.width))
            next.size.y = (original.size.y + 2 * moved.y).clamped(to: 16...Double(footage.height))
        }
        model.trackingSession = next
    }
}
