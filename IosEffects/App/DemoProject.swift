#if DEBUG
import Foundation

/// Sample content for the screenshots CI takes. Launch with `-demo` and one of the names in `prepare`.
enum DemoProject {
    static var screen: String? { UserDefaults.standard.string(forKey: "demo") }

    @MainActor
    static func create(in store: ProjectStore) throws -> URL {
        let url = try store.create(name: "Demo", settings: CompositionSettings(
            width: 1080, height: 1920, duration: 6, background: RGBA(hex: 0x14122B)))
        var project = try store.load(url)

        func layer(_ name: String, _ content: LayerContent, _ label: LayerLabel, x: Double, y: Double) -> Layer {
            let size = content.intrinsicSize ?? .zero
            var layer = Layer(name: name, content: content,
                              transform: LayerTransform(anchorPoint: Vec3(x: size.width / 2, y: size.height / 2),
                                                        position: Vec3(x: x, y: y)),
                              inPoint: 0, outPoint: 6)
            layer.label = label
            return layer
        }
        func shape(_ kind: ShapeContent.Kind, _ side: Double, _ hex: UInt32) -> LayerContent {
            .shape(ShapeContent(kind: kind, width: side, height: side, fill: RGBA(hex: hex)))
        }

        var title = layer("Title", .text(TextContent(string: "IosEffects", fontSize: 170, color: .white)), .pink,
                          x: 540, y: 960)
        title.outPoint = 5
        for (time, x, y) in [(0.0, 260.0, 1500.0), (1.5, 760.0, 960.0), (4.0, 540.0, 400.0)] {
            var keyframe = Keyframe(time: time, value: Vec3(x: x, y: y))
            keyframe.applyEasyEase()
            title.transform.position.insert(keyframe)
        }
        title.transform.position.setPathCurved(true, for: Set(title.transform.position.keyframes.map(\.id)))
        for (time, size) in [(0.0, 40.0), (1.0, 110.0), (2.2, 80.0), (4.0, 100.0)] {
            var keyframe = Keyframe(time: time, value: Vec3(x: size, y: size, z: 100))
            keyframe.applyEasyEase()
            title.transform.scale.insert(keyframe)
        }
        title.transform.rotationZ.expression = PropertyExpression(source: "wiggle(1, 6)", seed: 7)
        var star = layer("Star", shape(.star, 520, 0xFFC857), .yellow, x: 540, y: 520)
        star.transform.rotationZ.insert(Keyframe(time: 0, value: 0))
        star.transform.rotationZ.insert(Keyframe(time: 6, value: 90))
        star.hasMotionBlur = true
        star.inPoint = 0.5
        var card = layer("3D Card", .solid(color: RGBA(hex: 0x4C8DF0), width: 640, height: 400), .blue, x: 540, y: 1450)
        card.transform.is3D = true
        card.transform.rotationY.setValue(-40, at: 0)
        var glow = layer("Screen Circle", shape(.ellipse, 700, 0xD6336C), .red, x: 760, y: 1250)
        glow.blendMode = .screen

        project.compositions[0].layers = [title, star, glow, card]
        try store.save(project, to: url)
        return url
    }

    /// Sets up one screen. Returns whether the inspector should open.
    @MainActor
    static func prepare(_ model: EditorModel) -> Bool {
        guard let layer = model.composition.layers.first else { return false }
        model.selectedLayerID = layer.id
        model.seek(to: 2)
        switch screen {
        case "inspector":
            return true
        case "text-animators":
            model.seek(to: 0)
            if let preset = BuiltInTextPresets.all.first(where: { $0.name == "Rise Up" }) {
                model.applyTextPreset(preset, to: layer.id)
            }
            model.seek(to: 0.6)
            model.inspectorTab = .text
            return true
        case "text", "fonts", "text-presets":
            model.inspectorTab = .text
            return true
        case "effects":
            model.addEffect(.shake, to: layer.id)
            model.addEffect(.curves, to: layer.id)
            model.addEffect(.deepGlow, to: layer.id)
            model.inspectorTab = .effects
            model.addEffect(.rgbSplit, to: model.composition.layers[1].id)
            return true
        case "masks":
            let star = model.composition.layers[1].id
            model.selectedLayerID = star
            model.addCenteredMask(.ellipse, to: star)
            model.selectedPathPoint = 1
            model.inspectorTab = .masks
            return true
        case "mask-points":
            let card = model.composition.layers[3].id
            model.selectedLayerID = card
            model.addCenteredMask(.ellipse, to: card)
            model.selectedPathPoint = 1
            return false
        case "tracking":
            // Only the controls: there's no video to show in a sample project.
            model.addFootage(FootageContent(fileName: "sample.mov", kind: .video, width: 1080, height: 1920,
                                            duration: 4, frameRate: 30), name: "Video")
            if let video = model.selectedLayer {
                let frames = (0..<90).map { MotionTrack.Frame(time: Double($0) / 30, x: 540, y: 900, confidence: 0.97) }
                model.editLayer(video.id, "Track Motion") {
                    $0.tracks = [MotionTrack(name: "Region 1", kind: .region, origin: Vec2(x: 540, y: 900), frames: frames)]
                }
                if let tracked = model.selectedLayer { model.startTracking(.region, on: tracked) }
            }
            model.inspectorTab = .motion
            return true
        case "shapes":
            let star = model.composition.layers[1].id
            model.selectedLayerID = star
            model.addShape(ShapeItem(.repeater), to: star)
            model.inspectorTab = .shape
            return true
        case "browser":
            model.inspectorTab = .effects
            return true
        case "expression":
            model.expressionTarget = PropertyReference(layerID: layer.id, propertyID: "rotationZ")
            return true
        case "graph-value", "graph-speed":
            let isValue = screen == "graph-value"
            model.showsGraph = true
            model.graphMode = isValue ? .value : .speed
            if let property = layer.property(isValue ? "scale" : "position") {
                model.graphPropertyID = property.id
                let keyframe = property.keyframes(in: layer)[1]
                model.selectedKeyframes = [KeyframeReference(layerID: layer.id, propertyID: property.id,
                                                             keyframeID: keyframe.id)]
            }
            return false
        default:
            return false
        }
    }
}
#endif
