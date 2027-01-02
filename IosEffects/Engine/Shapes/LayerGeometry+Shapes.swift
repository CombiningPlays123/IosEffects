import Foundation
import simd

extension LayerGeometry {
    /// A shape layer's items at this moment, in layer pixels from the layer's center.
    func drawing(of layer: Layer) -> ShapeDrawing? {
        layer.shapes.map { items in
            ShapeDrawing(items, time: layer.layerTime(at: time)) { EffectValues($0, layer: layer, geometry: self) }
        }
    }

    /// The box to show around a layer, in layer pixels. Shapes can reach past the size they started with.
    func box(of layer: Layer, in project: Project) -> CGRect? {
        guard let size = project.size(of: layer, in: composition) else { return nil }
        let box = CGRect(origin: .zero, size: size)
        guard layer.isShape, let bounds = drawing(of: layer)?.bounds else { return box }
        return bounds.offsetBy(dx: box.midX, dy: box.midY)
    }

    /// Where the numbers of a mask or a shape's path land on screen.
    func pathSpace(of ownerID: UUID, on layer: Layer) -> PathSpace {
        var space = PathSpace(plane: PlaneProjection(screenMatrix(for: layer)))
        if let groups = layer.shapes?.groups(around: ownerID), let size = layer.content.intrinsicSize {
            space.toLayer = groups.reduce(.translation(size.width / 2, size.height / 2)) {
                $0 * ShapeDrawing.transform(EffectValues($1, layer: layer, geometry: self))
            }
        }
        return space
    }
}

/// Converts between a path's own numbers and composition pixels.
struct PathSpace {
    var plane: PlaneProjection
    var toLayer = Affine.identity

    func toComposition(_ point: Vec2) -> SIMD2<Double>? {
        let place = toLayer.apply(point)
        return plane.toComposition(SIMD2(place.x, place.y))
    }

    func toPath(_ point: SIMD2<Double>) -> Vec2? {
        guard let inverse = toLayer.inverse, let place = plane.toPlane(point) else { return nil }
        return inverse.apply(Vec2(x: place.x, y: place.y))
    }
}
