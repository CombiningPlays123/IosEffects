#if DEBUG
import Foundation

/// Sample content for the screenshots CI takes. Launch with `-demo editor` or `-demo inspector`.
enum DemoProject {
    static var screen: String? { UserDefaults.standard.string(forKey: "demo") }
    static var opensInspector: Bool { screen == "inspector" }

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
        for (time, y) in [(0.0, 1400.0), (1.5, 960.0), (4.0, 900.0)] {
            var keyframe = Keyframe(time: time, value: Vec3(x: 540, y: y))
            keyframe.applyEasyEase()
            title.transform.position.insert(keyframe)
        }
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
}
#endif
