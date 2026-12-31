import Foundation

struct Layer: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var content: LayerContent
    var transform: LayerTransform
    /// All times are in composition seconds.
    var inPoint: Double
    var outPoint: Double
    /// Composition time at which the layer's own time is zero.
    var startTime: Double = 0
    var parentID: UUID?
    var isVisible = true
    var isSolo = false
    var isLocked = false

    func isActive(at time: Double) -> Bool {
        time >= inPoint && time < outPoint
    }
}

enum LayerContent: Codable, Equatable, Sendable {
    case solid(color: RGBA, width: Int, height: Int)
    case null
    case adjustment
    case precomp(compositionID: UUID)
}

struct LayerTransform: Codable, Equatable, Sendable {
    var anchorPoint: AnimatableProperty<Vec3>
    var position: AnimatableProperty<Vec3>
    /// Percent.
    var scale = AnimatableProperty(Vec3(x: 100, y: 100, z: 100))
    /// Degrees.
    var rotationX = AnimatableProperty(0.0)
    var rotationY = AnimatableProperty(0.0)
    var rotationZ = AnimatableProperty(0.0)
    /// Percent.
    var opacity = AnimatableProperty(100.0)
    var is3D = false

    init(anchorPoint: Vec3, position: Vec3) {
        self.anchorPoint = AnimatableProperty(anchorPoint, isSpatial: true)
        self.position = AnimatableProperty(position, isSpatial: true)
    }
}
