import SwiftUI

/// An outline's curve, points and handles, in viewer points.
struct PathHandles {
    struct Tangent {
        var index: Int
        var side: KeyframeSide
        var origin: CGPoint
        var point: CGPoint
    }

    enum Grab: Equatable {
        case point(Int)
        case tangent(Int, KeyframeSide)
        /// Inside the outline, or on it.
        case whole
    }

    static let touchRadius = 20.0

    let active: ActivePath
    private(set) var outline = Path()
    private(set) var points: [CGPoint] = []
    private(set) var tangents: [Tangent] = []

    /// `nil` when part of the outline is behind the camera.
    init?(_ active: ActivePath, selected: Int?, transform: ViewerTransform) {
        self.active = active
        func view(_ point: Vec2) -> CGPoint? { active.space.toComposition(point).map(transform.toView) }
        let shape = active.shape
        for point in shape.points {
            guard let place = view(point.position) else { return nil }
            points.append(place)
        }
        outline = Self.outline(shape) { view($0) }
        // The chosen point and its neighbors show their handles.
        let count = points.count
        for (index, point) in shape.points.enumerated() {
            guard let selected, abs(index - selected) <= 1 || (shape.isClosed && abs(index - selected) == count - 1)
            else { continue }
            for (side, handle) in [(KeyframeSide.incoming, point.tangentIn), (.outgoing, point.tangentOut)]
            where handle != .zero {
                if let end = view(point.position + handle) {
                    tangents.append(Tangent(index: index, side: side, origin: points[index], point: end))
                }
            }
        }
    }

    static func outline(_ shape: PathShape, view: (Vec2) -> CGPoint?) -> Path {
        var path = Path()
        guard let first = shape.points.first, let start = view(first.position) else { return path }
        path.move(to: start)
        for segment in shape.segments {
            guard let b = view(segment.b), let c = view(segment.c), let d = view(segment.d) else { continue }
            path.addCurve(to: d, control1: b, control2: c)
        }
        if shape.isClosed { path.closeSubpath() }
        return path
    }

    func grab(at touch: CGPoint) -> Grab? {
        func distance(_ point: CGPoint) -> Double { hypot(point.x - touch.x, point.y - touch.y) }
        if let nearest = tangents.min(by: { distance($0.point) < distance($1.point) }),
           distance(nearest.point) < Self.touchRadius,
           // A short handle sits right on its point, which should win.
           distance(nearest.point) <= distance(nearest.origin) {
            return .tangent(nearest.index, nearest.side)
        }
        if let index = point(near: touch) { return .point(index) }
        return active.shape.isClosed && outline.contains(touch) ? .whole : nil
    }

    func point(near touch: CGPoint) -> Int? {
        let nearest = points.indices.map { ($0, hypot(points[$0].x - touch.x, points[$0].y - touch.y)) }
            .min { $0.1 < $1.1 }
        return nearest.flatMap { $0.1 < Self.touchRadius ? $0.0 : nil }
    }

    /// The place on the outline under a finger.
    func place(near touch: CGPoint, transform: ViewerTransform) -> (segment: Int, t: Double)? {
        let steps = 40
        var best: (segment: Int, t: Double, distance: Double)?
        for (index, segment) in active.shape.segments.enumerated() {
            for step in 1..<steps {
                let t = Double(step) / Double(steps)
                guard let point = active.space.toComposition(segment.point(at: t)).map(transform.toView) else { continue }
                let distance = Double(hypot(point.x - touch.x, point.y - touch.y))
                if distance < best?.distance ?? 16 { best = (index, t, distance) }
            }
        }
        return best.map { ($0.segment, $0.t) }
    }
}

/// Turns touches on the viewer into drawing and point editing.
@MainActor
struct PathTouch {
    private enum Drag {
        case pen
        case box(UUID?)
        case edit(PathHandles.Grab, original: PathShape, start: Vec2)
    }

    private var drag: Drag?

    mutating func tap(at touch: CGPoint, _ model: EditorModel, _ transform: ViewerTransform) {
        if let session = model.drawing {
            guard session.tool == .pen else { return }
            if closes(at: touch, model, transform) { return model.closePenPath() }
            return model.addPenPoint(at: transform.toComposition(touch))
        }
        guard let active = model.activePath,
              let handles = PathHandles(active, selected: model.selectedPathPoint, transform: transform) else { return }
        if let index = handles.point(near: touch) {
            model.selectedPathPoint = model.selectedPathPoint == index ? nil : index
        } else if let place = handles.place(near: touch, transform: transform) {
            var shape = active.shape
            shape.insertPoint(onSegment: place.segment, at: place.t)
            model.setPath(shape, of: active.reference, "Add Point")
            model.selectedPathPoint = place.segment + 1
        } else {
            model.selectedPathPoint = nil
        }
    }

    mutating func pan(_ gesture: PanGesture, _ model: EditorModel, _ transform: ViewerTransform) {
        let point = transform.toComposition(gesture.location)
        if gesture.phase == .began { begin(gesture, model, transform) }
        switch drag {
        case .pen:
            model.curvePenPoint(toward: point)
        case .box(let item):
            drag = .box(model.drawBox(from: transform.toComposition(gesture.start), to: point, updating: item))
        case .edit(let grab, let original, let start):
            guard let active = model.activePath, let place = active.space.toPath(point) else { break }
            model.setPath(Self.move(grab, of: original, by: place - start), of: active.reference, mergeKey: "path-drag")
        case nil:
            break
        }
        guard gesture.phase == .ended else { return }
        if case .box(let item) = drag { model.finishBox(item) }
        drag = nil
        model.endGesture()
    }

    private mutating func begin(_ gesture: PanGesture, _ model: EditorModel, _ transform: ViewerTransform) {
        drag = nil
        model.stop()
        if let session = model.drawing {
            guard session.tool == .pen else {
                drag = .box(nil)
                return
            }
            if closes(at: gesture.start, model, transform) { return model.closePenPath() }
            model.addPenPoint(at: transform.toComposition(gesture.start))
            drag = .pen
            return
        }
        guard let active = model.activePath,
              let handles = PathHandles(active, selected: model.selectedPathPoint, transform: transform),
              let grab = handles.grab(at: gesture.start),
              let start = active.space.toPath(transform.toComposition(gesture.start)) else { return }
        if case .point(let index) = grab { model.selectedPathPoint = index }
        drag = .edit(grab, original: active.shape, start: start)
    }

    private func closes(at touch: CGPoint, _ model: EditorModel, _ transform: ViewerTransform) -> Bool {
        guard let active = model.activePath, active.shape.points.count > 1,
              let handles = PathHandles(active, selected: nil, transform: transform),
              let first = handles.points.first else { return false }
        return hypot(first.x - touch.x, first.y - touch.y) < PathHandles.touchRadius
    }

    static func move(_ grab: PathHandles.Grab, of shape: PathShape, by offset: Vec2) -> PathShape {
        var shape = shape
        switch grab {
        case .whole:
            return shape.moved(by: offset)
        case .point(let index):
            shape.points[index].position = shape.points[index].position + offset
        case .tangent(let index, let side):
            let point = shape.points[index]
            let old = side == .incoming ? point.tangentIn : point.tangentOut
            let other = side == .incoming ? point.tangentOut : point.tangentIn
            let new = old + offset
            // Smooth points stay smooth: the far handle turns along, at its own length.
            let isSmooth = abs(old.x * other.y - old.y * other.x) < 0.02 * old.length * other.length
                && old.x * other.x + old.y * other.y < 0
            let turned = isSmooth && new.length > 1e-6 ? new * (-other.length / new.length) : other
            shape.points[index].tangentIn = side == .incoming ? new : turned
            shape.points[index].tangentOut = side == .incoming ? turned : new
        }
        return shape
    }
}
