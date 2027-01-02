import Foundation

/// The outline and drag handles of a selected layer, in viewer points.
struct SelectionBox {
    enum Handle: Equatable {
        /// Direction from the layer's center: corners such as (1, -1) and edge middles such as (1, 0).
        case scale(x: Double, y: Double)
        case rotate
        case body
    }

    static let touchRadius = 22.0

    var corners: [CGPoint]
    var handles: [(handle: Handle, point: CGPoint)]
    var rotateHandle: CGPoint
    var topCenter: CGPoint

    /// `nil` when the layer has no box or is out of view behind the camera.
    @MainActor
    init?(layer: Layer, model: EditorModel, transform: ViewerTransform) {
        self.init(layer: layer, project: model.project, geometry: model.geometry, transform: transform)
    }

    init?(layer: Layer, project: Project, geometry: LayerGeometry, transform: ViewerTransform) {
        guard let box = geometry.box(of: layer, in: project) else { return nil }
        let plane = PlaneProjection(geometry.screenMatrix(for: layer))
        func point(_ x: Double, _ y: Double) -> CGPoint? {
            plane.toComposition(SIMD2(box.minX + (x + 1) / 2 * box.width, box.minY + (y + 1) / 2 * box.height)).map(transform.toView)
        }
        guard let a = point(-1, -1), let b = point(1, -1), let c = point(1, 1), let d = point(-1, 1),
              let top = point(0, -1), let center = point(0, 0) else { return nil }
        corners = [a, b, c, d]
        topCenter = top

        let dx = top.x - center.x
        let dy = top.y - center.y
        let distance = max(hypot(dx, dy), 0.001)
        rotateHandle = CGPoint(x: top.x + dx / distance * 30, y: top.y + dy / distance * 30)

        let directions: [(Double, Double)] = [(-1, -1), (1, -1), (1, 1), (-1, 1), (0, -1), (1, 0), (0, 1), (-1, 0)]
        handles = []
        for (x, y) in directions {
            if let position = point(x, y) { handles.append((handle: .scale(x: x, y: y), point: position)) }
        }
    }

    /// The handle nearest a touch, or `.body` inside the outline.
    func handle(at touch: CGPoint) -> Handle? {
        let all = handles + [(handle: .rotate, point: rotateHandle)]
        let nearest = all.map { ($0.handle, hypot($0.point.x - touch.x, $0.point.y - touch.y)) }
            .min { $0.1 < $1.1 }
        let isInside = contains(touch)
        // On small layers the handles would cover everything, so inside touches must land closer.
        let reach = isInside ? min(Self.touchRadius, shortestSide / 4) : Self.touchRadius
        if let nearest, nearest.1 <= reach { return nearest.0 }
        return isInside ? .body : nil
    }

    private var shortestSide: Double {
        min(hypot(corners[1].x - corners[0].x, corners[1].y - corners[0].y),
            hypot(corners[3].x - corners[0].x, corners[3].y - corners[0].y))
    }

    func contains(_ point: CGPoint) -> Bool {
        let sides = corners.indices.map { index -> Double in
            let a = corners[index]
            let b = corners[(index + 1) % corners.count]
            return (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x)
        }
        return sides.allSatisfy { $0 >= 0 } || sides.allSatisfy { $0 <= 0 }
    }
}
