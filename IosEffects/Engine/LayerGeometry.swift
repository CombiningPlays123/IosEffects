import Foundation
import simd

/// Where layers land in the composition at one moment: parenting, 3D and the active camera.
/// Layer space is in pixels with the origin at the top left, y down and z pointing away from the viewer.
struct LayerGeometry {
    let composition: Composition
    let time: Double

    var size: SIMD2<Double> {
        SIMD2(Double(composition.settings.width), Double(composition.settings.height))
    }

    /// A property's value now, with its expression applied.
    func value<Value>(_ property: AnimatableProperty<Value>, of layer: Layer) -> Value {
        let layerTime = layer.layerTime(at: time)
        guard property.expression?.isEnabled == true else { return property.value(at: layerTime) }
        return property.value(at: layerTime, in: expressionContext(for: layer))
    }

    func expressionContext(for layer: Layer) -> ExpressionContext {
        let index = composition.layers.firstIndex { $0.id == layer.id } ?? 0
        let seed = withUnsafeBytes(of: layer.id.uuid) { $0.loadUnaligned(as: UInt64.self) }
        return ExpressionContext(time: time, index: index + 1, seed: seed)
    }

    /// Layer space to homogeneous composition pixels.
    func screenMatrix(for layer: Layer) -> double4x4 {
        project(worldMatrix(for: layer), is3D: layer.transform.is3D)
    }

    /// The space a layer's `position` lives in, at the layer's own depth, to homogeneous composition pixels.
    func positionPlaneMatrix(for layer: Layer, depth: Double? = nil) -> double4x4 {
        let is3D = layer.transform.is3D
        let depth = is3D ? depth ?? layer.transform.position.value(at: layer.layerTime(at: time)).z : 0
        return project(parentMatrix(for: layer, as3D: is3D) * .translation(SIMD3(0, 0, depth)), is3D: is3D)
    }

    func worldMatrix(for layer: Layer) -> double4x4 {
        let is3D = layer.transform.is3D
        return parentMatrix(for: layer, as3D: is3D) * localMatrix(for: layer, as3D: is3D)
    }

    /// Distance in front of the camera, for sorting 3D layers.
    func depth(of layer: Layer) -> Double {
        let anchor = value(layer.transform.anchorPoint, of: layer)
        return (camera.view * worldMatrix(for: layer) * SIMD4(anchor.x, anchor.y, anchor.z, 1)).z
    }

    /// The default camera makes a 3D layer at z = 0 look identical to a 2D one.
    static func defaultZoom(width: Int) -> Double { Double(width) * 50 / 36 }

    private func project(_ world: double4x4, is3D: Bool) -> double4x4 {
        guard is3D else {
            var flat = world
            for column in 0..<4 { flat[column].z = 0 }
            return flat
        }
        let camera = self.camera
        return Self.projection(center: size / 2, zoom: camera.zoom) * camera.view * world
    }

    private static func projection(center: SIMD2<Double>, zoom: Double) -> double4x4 {
        double4x4(rows: [
            SIMD4(zoom, 0, center.x, 0),
            SIMD4(0, zoom, center.y, 0),
            SIMD4(0, 0, 1, -1), // clips anything closer than one pixel
            SIMD4(0, 0, 1, 0)
        ])
    }

    /// A camera that faces `center` and leaves everything at z = 0 where it is.
    static func frontView(center: SIMD2<Double>, zoom: Double) -> double4x4 {
        projection(center: center, zoom: zoom) * .translation(SIMD3(-center.x, -center.y, zoom))
    }

    private func parentMatrix(for layer: Layer, as3D: Bool) -> double4x4 {
        var matrix = matrix_identity_double4x4
        var visited: Set<UUID> = [layer.id]
        var next = composition.layer(layer.parentID)
        while let parent = next, visited.insert(parent.id).inserted {
            matrix = localMatrix(for: parent, as3D: as3D && parent.transform.is3D) * matrix
            next = composition.layer(parent.parentID)
        }
        return matrix
    }

    private func localMatrix(for layer: Layer, as3D: Bool) -> double4x4 {
        let transform = layer.transform
        var position = value(transform.position, of: layer).simd
        var anchor = value(transform.anchorPoint, of: layer).simd
        var scale = value(transform.scale, of: layer).simd / 100
        let rotationZ = double4x4.rotation(degrees: value(transform.rotationZ, of: layer), axis: SIMD3(0, 0, 1))
        guard as3D else {
            position.z = 0
            anchor.z = 0
            scale.z = 1
            return .translation(position) * rotationZ * .scale(scale) * .translation(-anchor)
        }
        return .translation(position) * tilt(of: layer) * rotationZ * .scale(scale) * .translation(-anchor)
    }

    private func tilt(of layer: Layer) -> double4x4 {
        .rotation(degrees: value(layer.transform.rotationX, of: layer), axis: SIMD3(1, 0, 0))
            * .rotation(degrees: value(layer.transform.rotationY, of: layer), axis: SIMD3(0, 1, 0))
    }

    private var camera: (view: double4x4, zoom: Double) {
        guard let layer = composition.layers.first(where: {
            $0.content == .camera && $0.isVisible && $0.isActive(at: time)
        }) else {
            let zoom = Self.defaultZoom(width: composition.settings.width)
            return (.translation(SIMD3(-size.x / 2, -size.y / 2, zoom)), zoom)
        }
        let position = value(layer.transform.position, of: layer).simd
        let target = value(layer.transform.anchorPoint, of: layer).simd
        let world = parentMatrix(for: layer, as3D: true)
            * .translation(position)
            * .looking(along: target - position)
            * tilt(of: layer)
            * .rotation(degrees: value(layer.transform.rotationZ, of: layer), axis: SIMD3(0, 0, 1))
        return (world.inverse, max(value(layer.cameraZoom, of: layer), 1))
    }
}

/// Maps points on a layer's flat surface to composition pixels and back.
struct PlaneProjection {
    private let forward: double3x3

    init(_ matrix: double4x4) {
        func column(_ index: Int) -> SIMD3<Double> {
            SIMD3(matrix[index].x, matrix[index].y, matrix[index].w)
        }
        forward = double3x3(column(0), column(1), column(3))
    }

    /// `nil` when the point is behind the camera.
    func toComposition(_ point: SIMD2<Double>) -> SIMD2<Double>? {
        let result = forward * SIMD3(point, 1)
        guard result.z > 1e-9 else { return nil }
        return SIMD2(result.x, result.y) / result.z
    }

    /// `nil` when the layer is edge-on or scaled to nothing.
    func toPlane(_ point: SIMD2<Double>) -> SIMD2<Double>? {
        guard abs(forward.determinant) > 1e-12 else { return nil }
        let result = forward.inverse * SIMD3(point, 1)
        guard abs(result.z) > 1e-12 else { return nil }
        return SIMD2(result.x, result.y) / result.z
    }
}

extension Vec3 {
    var simd: SIMD3<Double> { SIMD3(x, y, z) }
}

extension double4x4 {
    static func translation(_ t: SIMD3<Double>) -> double4x4 {
        var matrix = matrix_identity_double4x4
        matrix[3] = SIMD4(t, 1)
        return matrix
    }

    static func scale(_ s: SIMD3<Double>) -> double4x4 {
        double4x4(diagonal: SIMD4(s, 1))
    }

    static func rotation(degrees: Double, axis: SIMD3<Double>) -> double4x4 {
        double4x4(simd_quatd(angle: degrees * .pi / 180, axis: axis))
    }

    /// Turns the +z axis toward `direction`, keeping y pointing down.
    static func looking(along direction: SIMD3<Double>) -> double4x4 {
        guard length(direction) > 1e-9 else { return matrix_identity_double4x4 }
        let forward = normalize(direction)
        let down: SIMD3<Double> = abs(forward.y) > 0.9999 ? SIMD3(0, 0, 1) : SIMD3(0, 1, 0)
        let right = normalize(cross(down, forward))
        return double4x4(SIMD4(right, 0), SIMD4(cross(forward, right), 0), SIMD4(forward, 0), SIMD4(0, 0, 0, 1))
    }
}
