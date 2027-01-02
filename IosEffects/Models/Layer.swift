import Foundation

struct Layer: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var content: LayerContent
    var transform: LayerTransform
    /// In, out and start are in composition seconds. Keyframes are in layer seconds, so they move with the layer.
    var inPoint: Double
    var outPoint: Double
    /// Composition time at which the layer's own time is zero.
    var startTime = 0.0
    var parentID: UUID?
    var blendMode = BlendMode.normal
    var label = LayerLabel.blue
    var isVisible = true
    var isSolo = false
    var isLocked = false
    var hasMotionBlur = false
    /// Distance in pixels from a camera layer to the plane shown at 100% size. Unused by other layers.
    var cameraZoom = AnimatableProperty(1500.0)
    /// What a shape layer draws, topmost first. `nil` until its ready-made shape is unpacked.
    var shapes: [ShapeItem]?
    /// Combined from first to last, before effects.
    var masks: [Mask] = []
    /// The layer that decides where this one shows.
    var matte: TrackMatte?
    /// Movement found in this layer's video.
    var tracks: [MotionTrack] = []
    /// Applied from first to last.
    var effects: [EffectInstance] = []
    /// When set, maps layer seconds to seconds in the layer's source.
    var timeRemap: AnimatableProperty<Double>?
    /// Moves, styles and reveals single characters. Only text layers use it.
    var textAnimation = TextAnimation()

    func isActive(at time: Double) -> Bool {
        // The tolerance keeps rounding from hiding a layer on its first frame.
        time >= inPoint - 0.0005 && time < outPoint - 0.0005
    }

    func layerTime(at compositionTime: Double) -> Double { compositionTime - startTime }
}

extension Layer {
    /// Fields added after a project was saved fall back to their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name),
                  content: try c.decode(LayerContent.self, forKey: .content),
                  transform: try c.decode(LayerTransform.self, forKey: .transform),
                  inPoint: try c.decode(Double.self, forKey: .inPoint),
                  outPoint: try c.decode(Double.self, forKey: .outPoint))
        id = try c.decode(UUID.self, forKey: .id)
        startTime = try c.decodeIfPresent(Double.self, forKey: .startTime) ?? startTime
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        blendMode = try c.decodeIfPresent(BlendMode.self, forKey: .blendMode) ?? blendMode
        label = try c.decodeIfPresent(LayerLabel.self, forKey: .label) ?? label
        isVisible = try c.decodeIfPresent(Bool.self, forKey: .isVisible) ?? isVisible
        isSolo = try c.decodeIfPresent(Bool.self, forKey: .isSolo) ?? isSolo
        isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? isLocked
        hasMotionBlur = try c.decodeIfPresent(Bool.self, forKey: .hasMotionBlur) ?? hasMotionBlur
        cameraZoom = try c.decodeIfPresent(AnimatableProperty<Double>.self, forKey: .cameraZoom) ?? cameraZoom
        shapes = try c.decodeIfPresent([ShapeItem].self, forKey: .shapes)
        unpackShape()
        masks = try c.decodeIfPresent([Mask].self, forKey: .masks) ?? []
        matte = try c.decodeIfPresent(TrackMatte.self, forKey: .matte)
        tracks = try c.decodeIfPresent([MotionTrack].self, forKey: .tracks) ?? []
        effects = try c.decodeIfPresent([EffectInstance].self, forKey: .effects) ?? []
        timeRemap = try c.decodeIfPresent(AnimatableProperty<Double>.self, forKey: .timeRemap)
        textAnimation = try c.decodeIfPresent(TextAnimation.self, forKey: .textAnimation) ?? textAnimation
    }
}

struct LayerTransform: Codable, Equatable, Sendable {
    /// Camera layers use this as their point of interest.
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
