import Foundation

/// The selected layer's animated position drawn over the frame, in viewer points.
struct MotionPath {
    struct Node {
        var id: UUID
        var point: CGPoint
        var isSelected: Bool
    }

    struct Tangent {
        var id: UUID
        var side: KeyframeSide
        var origin: CGPoint
        var point: CGPoint
    }

    static let touchRadius = 20.0
    private static let maxDots = 400

    /// One dot per frame, so their spacing shows speed.
    private(set) var dots: [CGPoint] = []
    private(set) var nodes: [Node] = []
    private(set) var tangents: [Tangent] = []

    /// `nil` when the position isn't animated.
    init?(layer: Layer, geometry: LayerGeometry, transform: ViewerTransform, selected: Set<UUID>) {
        let position = layer.transform.position
        guard let first = position.keyframes.first, let last = position.keyframes.last else { return nil }

        func view(_ value: Vec3) -> CGPoint? {
            PlaneProjection(geometry.positionPlaneMatrix(for: layer, depth: value.z))
                .toComposition(SIMD2(value.x, value.y)).map(transform.toView)
        }
        let frames = (last.time - first.time) * geometry.composition.settings.frameRate
        let count = Int(frames.clamped(to: 1...Double(Self.maxDots)))
        dots = (0...count).compactMap {
            view(position.value(at: first.time + (last.time - first.time) * Double($0) / Double(count)))
        }

        let layerTime = layer.layerTime(at: geometry.time)
        for keyframe in position.keyframes {
            guard let point = view(keyframe.value) else { continue }
            let isSelected = selected.contains(keyframe.id)
            nodes.append(Node(id: keyframe.id, point: point, isSelected: isSelected))
            guard isSelected || abs(keyframe.time - layerTime) < 0.0005 else { continue }
            for (side, tangent) in [(KeyframeSide.incoming, keyframe.tangentIn), (.outgoing, keyframe.tangentOut)] {
                // The path's outer ends have nothing to bend.
                if side == .incoming ? keyframe.id == first.id : keyframe.id == last.id { continue }
                guard let tangent, tangent != .zero, let end = view(Self.add(keyframe.value, tangent)) else { continue }
                tangents.append(Tangent(id: keyframe.id, side: side, origin: point, point: end))
            }
        }
    }

    enum Grab: Equatable {
        case node(UUID)
        case tangent(UUID, KeyframeSide)
    }

    func grab(at touch: CGPoint) -> Grab? {
        func distance(_ point: CGPoint) -> Double { hypot(point.x - touch.x, point.y - touch.y) }
        let nearest = tangents.map { (Grab.tangent($0.id, $0.side), distance($0.point)) }.min { $0.1 < $1.1 }
        if let nearest, nearest.1 < Self.touchRadius { return nearest.0 }
        let node = nodes.map { (Grab.node($0.id), distance($0.point)) }.min { $0.1 < $1.1 }
        if let node, node.1 < Self.touchRadius { return node.0 }
        return nil
    }

    static func add(_ a: Vec3, _ b: Vec3) -> Vec3 { Vec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
}

/// Dragging a keyframe or a tangent handle on the motion path.
struct MotionPathDrag {
    let grab: MotionPath.Grab
    let layerID: UUID
    private let keyframe: Keyframe<Vec3>
    private let plane: PlaneProjection
    private let start: SIMD2<Double>

    /// `start` is in composition pixels.
    init?(grab: MotionPath.Grab, layer: Layer, geometry: LayerGeometry, start: SIMD2<Double>) {
        let id = switch grab {
        case .node(let id), .tangent(let id, _): id
        }
        guard let keyframe = layer.transform.position.keyframes.first(where: { $0.id == id }) else { return nil }
        self.grab = grab
        self.keyframe = keyframe
        layerID = layer.id
        plane = PlaneProjection(geometry.positionPlaneMatrix(for: layer, depth: keyframe.value.z))
        self.start = start
    }

    func apply(at point: SIMD2<Double>, to layer: inout Layer) {
        guard let from = plane.toPlane(start), let to = plane.toPlane(point) else { return }
        let change = Vec3(x: (to.x - from.x).rounded(), y: (to.y - from.y).rounded())
        layer.transform.position.updateKeyframes([keyframe.id]) { target in
            switch grab {
            case .node:
                target.value = MotionPath.add(keyframe.value, change)
            case .tangent(_, .outgoing):
                let moved = MotionPath.add(keyframe.tangentOut ?? .zero, change)
                target.tangentOut = moved
                target.tangentIn = Self.mirrored(moved, length: keyframe.tangentIn)
            case .tangent(_, .incoming):
                let moved = MotionPath.add(keyframe.tangentIn ?? .zero, change)
                target.tangentIn = moved
                target.tangentOut = Self.mirrored(moved, length: keyframe.tangentOut)
            }
        }
    }

    /// Points the opposite handle the other way, at its own length, so the path stays smooth.
    private static func mirrored(_ tangent: Vec3, length other: Vec3?) -> Vec3? {
        guard let other else { return nil }
        func size(_ v: Vec3) -> Double { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
        guard size(tangent) > 1e-6 else { return other }
        let ratio = -size(other) / size(tangent)
        return Vec3(x: tangent.x * ratio, y: tangent.y * ratio, z: tangent.z * ratio)
    }
}
