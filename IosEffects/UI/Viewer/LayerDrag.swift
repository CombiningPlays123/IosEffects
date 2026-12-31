import Foundation

/// Turns a finger drag on a handle into new transform values, always measured from where the drag began.
struct LayerDrag {
    let handle: SelectionBox.Handle
    let layerID: UUID
    private let start: SIMD2<Double>
    private let layerTime: Double
    private let position: Vec3
    private let scale: Vec3
    private let rotation: Double
    private let anchor: Vec3
    private let positionPlane: PlaneProjection
    private let layerPlane: PlaneProjection
    /// Angle dragged so far, so turning past 180° keeps counting.
    private var turned = 0.0
    private var lastAngle: Double?

    init(handle: SelectionBox.Handle, layer: Layer, geometry: LayerGeometry, start: SIMD2<Double>) {
        self.handle = handle
        self.start = start
        layerID = layer.id
        layerTime = layer.layerTime(at: geometry.time)
        position = layer.transform.position.value(at: layerTime)
        scale = layer.transform.scale.value(at: layerTime)
        rotation = layer.transform.rotationZ.value(at: layerTime)
        anchor = layer.transform.anchorPoint.value(at: layerTime)
        positionPlane = PlaneProjection(geometry.positionPlaneMatrix(for: layer))
        layerPlane = PlaneProjection(geometry.screenMatrix(for: layer))
    }

    /// `point` is in composition pixels.
    mutating func apply(at point: SIMD2<Double>, to layer: inout Layer) {
        switch handle {
        case .body:
            guard let from = positionPlane.toPlane(start), let to = positionPlane.toPlane(point) else { return }
            var moved = position
            moved.x += (to.x - from.x).rounded()
            moved.y += (to.y - from.y).rounded()
            layer.transform.position.setValue(moved, at: layerTime)

        case .rotate:
            guard let center = layerPlane.toComposition(SIMD2(anchor.x, anchor.y)) else { return }
            let angle = atan2(point.y - center.y, point.x - center.x)
            let previous = lastAngle ?? atan2(start.y - center.y, start.x - center.x)
            turned += remainder(angle - previous, 2 * .pi)
            lastAngle = angle
            var degrees = rotation + turned * 180 / .pi
            // Settle on multiples of 45°.
            let snapped = (degrees / 45).rounded() * 45
            degrees = abs(degrees - snapped) < 2 ? snapped : (degrees * 10).rounded() / 10
            layer.transform.rotationZ.setValue(degrees, at: layerTime)

        case .scale(let x, let y):
            guard let from = layerPlane.toPlane(start), let to = layerPlane.toPlane(point) else { return }
            let before = SIMD2(from.x - anchor.x, from.y - anchor.y)
            let after = SIMD2(to.x - anchor.x, to.y - anchor.y)
            var scaled = scale
            if x != 0 && y != 0 {
                let size = before.x * before.x + before.y * before.y
                guard size > 1e-6 else { return }
                let ratio = (after.x * before.x + after.y * before.y) / size
                scaled.x = Self.tidy(scale.x * ratio)
                scaled.y = Self.tidy(scale.y * ratio)
                if layer.transform.is3D { scaled.z = Self.tidy(scale.z * ratio) }
            } else if x != 0, abs(before.x) > 1e-3 {
                scaled.x = Self.tidy(scale.x * after.x / before.x)
            } else if y != 0, abs(before.y) > 1e-3 {
                scaled.y = Self.tidy(scale.y * after.y / before.y)
            }
            layer.transform.scale.setValue(scaled, at: layerTime)
        }
    }

    /// One decimal, and never exactly zero, which would leave nothing to grab.
    private static func tidy(_ value: Double) -> Double {
        let rounded = (value * 10).rounded() / 10
        return rounded == 0 ? 0.1 : rounded
    }
}
