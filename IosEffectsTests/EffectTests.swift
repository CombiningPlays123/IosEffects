import Metal
import UIKit
import XCTest
@testable import IosEffects

@MainActor
final class EffectTests: XCTestCase {
    private var renderer: Renderer!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
    }

    // MARK: Helpers

    private func solid(_ hex: UInt32, size: Int = 40, at center: Double = 20) -> Layer {
        Layer(name: "Solid", content: .solid(color: RGBA(hex: hex), width: size, height: size),
              transform: LayerTransform(anchorPoint: Vec3(x: Double(size) / 2, y: Double(size) / 2),
                                        position: Vec3(x: center, y: center)),
              inPoint: 0, outPoint: 1)
    }

    private func project(_ layers: Layer...) -> Project {
        var project = Project(name: "Test", settings: CompositionSettings(width: 40, height: 40, duration: 1))
        project.compositions[0].layers = layers
        return project
    }

    private func effect(_ definition: EffectDefinition, _ numbers: [String: Double] = [:],
                        size: Double = 40) -> EffectInstance {
        var effect = EffectInstance(definition, layerSize: CGSize(width: size, height: size))
        for (id, number) in numbers {
            switch effect.values[id] {
            case .toggle: effect.values[id] = .toggle(number != 0)
            case .choice: effect.values[id] = .choice(Int(number))
            default: effect.values[id] = .number(AnimatableProperty(number))
            }
        }
        return effect
    }

    private func render(_ project: Project, time: Double = 0, scale: Double = 1,
                        showsBackground: Bool = false) async throws -> MTLTexture {
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(
            of: project.mainCompositionID, in: project, at: time, scale: scale,
            showsBackground: showsBackground, using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        return texture
    }

    /// Red, green, blue and alpha, 0...255.
    private func pixel(_ project: Project, x: Int = 20, y: Int = 20, time: Double = 0) async throws -> [Int] {
        let texture = try await render(project, time: time)
        var bytes = [UInt8](repeating: 0, count: 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
        return [Int(bytes[2]), Int(bytes[1]), Int(bytes[0]), Int(bytes[3])]
    }

    private func assertClose(_ actual: [Int], _ expected: [Int], within tolerance: Int = 2, _ message: String = "",
                             line: UInt = #line) {
        XCTAssertTrue(zip(actual, expected).allSatisfy { abs($0 - $1) <= tolerance },
                      "\(message) \(actual) != \(expected)", line: line)
    }

    // MARK: Engine

    func testEffectsLeavePlacementAlone() async throws {
        var layer = solid(0xFF0000, size: 10, at: 25)
        layer.effects = [effect(.invert, size: 10)]
        let p = project(layer)
        assertClose(try await pixel(p, x: 25, y: 25), [0, 255, 255, 255])
        assertClose(try await pixel(p, x: 21, y: 21), [0, 255, 255, 255])
        assertClose(try await pixel(p, x: 18, y: 18), [0, 0, 0, 0])
    }

    func testDisabledEffectDoesNothing() async throws {
        var layer = solid(0xFF0000)
        layer.effects = [effect(.invert)]
        layer.effects[0].isEnabled = false
        assertClose(try await pixel(project(layer)), [255, 0, 0, 255])
    }

    func testEffectsRunInOrder() async throws {
        var layer = solid(0x333333)
        layer.effects = [effect(.fill), effect(.invert)]
        assertClose(try await pixel(project(layer)), [0, 0xC4, 0xCF, 255])
        layer.moveEffect(layer.effects[1].id, onto: layer.effects[0].id)
        assertClose(try await pixel(project(layer)), [0xFF, 0x3B, 0x30, 255])
    }

    func testBlurReachesPastTheLayer() async throws {
        var layer = solid(0xFFFFFF, size: 10)
        layer.effects = [effect(.gaussianBlur, ["radius": 8], size: 10)]
        let outside = try await pixel(project(layer), x: 12, y: 20)
        XCTAssertGreaterThan(outside[3], 20)
        XCTAssertLessThan(outside[3], 128)
        // White stays white: only coverage fades.
        assertClose(Array(outside[0..<3]), [outside[3], outside[3], outside[3]])
    }

    func testAnimatedParameter() async throws {
        var layer = solid(0xFF0000)
        var fill = effect(.fill)
        var opacity = AnimatableProperty(0.0)
        opacity.insert(Keyframe(time: 0, value: 0))
        opacity.insert(Keyframe(time: 0.5, value: 100))
        fill.values["opacity"] = .number(opacity)
        fill.values["color"] = .color(AnimatableProperty(RGBA(hex: 0x0000FF)))
        layer.effects = [fill]
        assertClose(try await pixel(project(layer)), [255, 0, 0, 255])
        assertClose(try await pixel(project(layer), time: 0.25), [128, 0, 128, 255])
        XCTAssertEqual(layer.timelineProperties.last?.title, "Fill: Opacity")
    }

    func testAdjustmentLayerChangesOnlyWhatItCoversBelow() async throws {
        var adjustment = solid(0, size: 40)
        adjustment.content = .adjustment
        adjustment.effects = [effect(.invert)]
        adjustment.transform.scale.setValue(Vec3(x: 50, y: 50, z: 100), at: 0)
        let above = solid(0x00FF00, size: 4)
        let p = project(above, adjustment, solid(0xFF0000))
        assertClose(try await pixel(p), [0, 255, 0, 255], "above")
        assertClose(try await pixel(p, x: 14, y: 14), [0, 255, 255, 255], "covered")
        assertClose(try await pixel(p, x: 4, y: 4), [255, 0, 0, 255], "outside")
        adjustment.transform.opacity.setValue(50, at: 0)
        assertClose(try await pixel(project(adjustment, solid(0xFF0000))), [128, 128, 128, 255], "half")
    }

    func testColorFormulas() async throws {
        func result(_ hex: UInt32, _ effect: EffectInstance) async throws -> [Int] {
            var layer = solid(hex)
            layer.effects = [effect]
            return try await pixel(project(layer))
        }
        for (name, definition) in [("curves", EffectDefinition.curves), ("levels", .levels), ("hue", .hueSaturation),
                                   ("exposure", .exposure), ("contrast", .brightnessContrast), ("vibrance", .vibrance)] {
            assertClose(try await result(0x3C78B4, effect(definition)), [0x3C, 0x78, 0xB4, 255], "\(name) at rest")
        }
        assertClose(try await result(0xFF0000, effect(.hueSaturation, ["hue": 120])), [0, 255, 0, 255])
        assertClose(try await result(0x808080, effect(.levels, ["inputWhite": 128])), [255, 255, 255, 255])
        assertClose(try await result(0xFFFFFF, effect(.gradientMap)), [0xFF, 0xE6, 0x6D, 255])
        assertClose(try await result(0xFF0000, effect(.changeToColor)), [0, 0x66, 0xFF, 255])
        assertClose(try await result(0x00FF00, effect(.changeToColor)), [0, 255, 0, 255])
    }

    func testStrokeSurroundsTheShape() async throws {
        var layer = solid(0xFF0000, size: 10)
        layer.effects = [effect(.stroke, ["size": 5], size: 10)]
        layer.effects[0].values["color"] = .color(AnimatableProperty(RGBA(hex: 0x0000FF)))
        let p = project(layer)
        assertClose(try await pixel(p), [255, 0, 0, 255])
        assertClose(try await pixel(p, x: 12, y: 20), [0, 0, 255, 255])
        assertClose(try await pixel(p, x: 8, y: 20), [0, 0, 0, 0])
        // The corner is round: 4 pixels out on both axes is more than 5 away.
        assertClose(try await pixel(p, x: 10, y: 10), [0, 0, 0, 0], within: 40)
    }

    func testChokerMovesTheEdge() async throws {
        var layer = solid(0xFF0000, size: 20)
        layer.effects = [effect(.simpleChoker, ["choke": 4], size: 20)]
        assertClose(try await pixel(project(layer), x: 12, y: 20), [0, 0, 0, 0])
        assertClose(try await pixel(project(layer), x: 15, y: 20), [255, 0, 0, 255])
        layer.effects = [effect(.simpleChoker, ["choke": -4], size: 20)]
        assertClose(try await pixel(project(layer), x: 7, y: 20), [255, 0, 0, 255])
        assertClose(try await pixel(project(layer), x: 4, y: 20), [0, 0, 0, 0])
    }

    func testChromaKey() async throws {
        for (hex, alpha) in [(UInt32(0x00B140), 0), (0x0A9A3C, 0), (0xE0AC8A, 255), (0xFFFFFF, 255), (0x202020, 255)] {
            var layer = solid(hex)
            layer.effects = [effect(.chromaKey)]
            let result = try await pixel(project(layer))
            XCTAssertEqual(result[3], alpha, accuracy: 3, String(hex, radix: 16))
        }
    }

    func testTransitionsStartWholeAndEndEmpty() async throws {
        for definition in EffectLibrary.all where definition.category == .transition {
            for (completion, alpha) in [(0.0, 255), (100, 0)] {
                var layer = solid(0xFFFFFF)
                layer.effects = [effect(definition, ["completion": completion])]
                for spot in [0, 20, 39] {
                    let result = try await pixel(project(layer), x: spot, y: spot)
                    XCTAssertEqual(result[3], alpha, "\(definition.title) \(completion)")
                }
            }
        }
    }

    func testLinearWipeDirection() async throws {
        var layer = solid(0xFFFFFF)
        layer.effects = [effect(.linearWipe, ["completion": 50])]
        assertClose(try await pixel(project(layer), x: 10), [0, 0, 0, 0])
        assertClose(try await pixel(project(layer), x: 30), [255, 255, 255, 255])
    }

    func testSetMatteUsesTheOtherLayer() async throws {
        var layer = solid(0xFF0000)
        var matte = solid(0x000000)
        matte.isVisible = false
        layer.effects = [effect(.setMatte, ["channel": 1])]
        layer.effects[0].values["matte"] = .layer(matte.id)
        assertClose(try await pixel(project(layer, matte)), [0, 0, 0, 0])
        layer.effects[0].values["invert"] = .toggle(true)
        assertClose(try await pixel(project(layer, matte)), [255, 0, 0, 255])
    }

    func testTransformEffectMovesPastTheLayer() async throws {
        var layer = solid(0xFF0000, size: 10)
        layer.effects = [effect(.transform, size: 10)]
        layer.effects[0].values["position"] = .point(AnimatableProperty(Vec3(x: 17, y: 5)))
        assertClose(try await pixel(project(layer), x: 32, y: 20), [255, 0, 0, 255])
        assertClose(try await pixel(project(layer), x: 20, y: 20), [0, 0, 0, 0])
    }

    func testCurveSpline() {
        XCTAssertEqual(CurveSpline([Vec2(x: 0, y: 0), Vec2(x: 1, y: 1)]).value(at: 0.3), 0.3, accuracy: 1e-9)
        let bent = CurveSpline([Vec2(x: 0, y: 0), Vec2(x: 0.5, y: 0.8), Vec2(x: 1, y: 0.8)])
        XCTAssertEqual(bent.value(at: 0.5), 0.8, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(bent.table.max() ?? 1, 0.8 + 1e-9)
    }

    func testSavingAndOlderProjects() throws {
        var layer = solid(0xFF0000)
        layer.effects = [effect(.curves), effect(.glow)]
        let data = try JSONEncoder().encode(layer)
        XCTAssertEqual(try JSONDecoder().decode(Layer.self, from: data), layer)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["effects"] = nil
        let old = try JSONDecoder().decode(Layer.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(old.effects.isEmpty)
        // A parameter missing from an old file uses its default.
        layer.effects[1].values["radius"] = nil
        let radius = try XCTUnwrap(layer.effectProperties.first { $0.id.hasSuffix("radius") })
        XCTAssertEqual(radius.values(in: layer, at: 0), [40])
    }

    // MARK: Gallery

    /// Settings for effects that do nothing until adjusted.
    private static let samples: [String: [String: Double]] = [
        "hueSaturation": ["hue": 120], "exposure": ["exposure": 1], "brightnessContrast": ["contrast": 50],
        "vibrance": ["vibrance": 100], "levels": ["gamma": 2], "sharpen": ["amount": 200],
        "transform": ["rotation": 20, "scaleX": 70, "scaleY": 70], "linearWipe": ["completion": 50, "feather": 60],
        "radialWipe": ["completion": 40], "venetianBlinds": ["completion": 50],
        "blockDissolve": ["completion": 50], "gradientWipe": ["completion": 50], "simpleChoker": ["choke": 8],
        "bulge": ["radiusX": 160, "radiusY": 160], "dropShadow": ["distance": 25]
    ]

    /// Draws every effect once. CI keeps the pictures so they can be looked at.
    func testEveryEffectRenders() async throws {
        let size = 360
        var pictures: [EffectCategory: [(String, UIImage)]] = [:]
        for definition in EffectLibrary.all {
            var project = Project(name: "Gallery", settings: CompositionSettings(width: size, height: size, duration: 4))
            func layer(_ content: LayerContent, _ x: Double, _ y: Double) -> Layer {
                let box = content.intrinsicSize ?? .zero
                return Layer(name: "Layer", content: content,
                             transform: LayerTransform(anchorPoint: Vec3(x: box.width / 2, y: box.height / 2),
                                                       position: Vec3(x: x, y: y)), inPoint: 0, outPoint: 4)
            }
            func shape(_ kind: ShapeContent.Kind, _ side: Double, _ hex: UInt32) -> LayerContent {
                .shape(ShapeContent(kind: kind, width: side, height: side, fill: RGBA(hex: hex)))
            }
            let nested = Composition(name: "Picture", settings: project.compositions[0].settings, layers: [
                layer(.text(TextContent(string: "Effect", fontSize: 80, color: .white)), 180, 270),
                layer(shape(.star, 170, 0xFFC857), 120, 120), layer(shape(.ellipse, 150, 0xD6336C), 240, 140),
                layer(shape(.roundedRectangle, 270, 0x2B59C3), 180, 180)
            ])
            project.compositions.append(nested)
            var picture = layer(.precomp(compositionID: nested.id), 180, 180)
            picture.transform = LayerTransform(anchorPoint: Vec3(x: 180, y: 180), position: Vec3(x: 180, y: 180))
            picture.effects = [effect(definition, Self.samples[definition.id] ?? [:], size: Double(size))]
            project.compositions[0].layers = [picture]
            project.compositions[0].settings.background = RGBA(hex: 0x30343C)
            let texture = try await render(project, time: 1, showsBackground: true)
            pictures[definition.category, default: []].append((definition.title, try image(texture)))
        }
        guard let folder = ProcessInfo.processInfo.environment["GALLERY"] else { return }
        for (category, items) in pictures {
            let columns = 4, side = 240
            let rows = (items.count + columns - 1) / columns
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let sheet = UIGraphicsImageRenderer(size: CGSize(width: columns * side, height: rows * (side + 24)),
                                                format: format).image { _ in
                for (index, item) in items.enumerated() {
                    let x = index % columns * side, y = index / columns * (side + 24)
                    item.1.draw(in: CGRect(x: x, y: y + 24, width: side - 4, height: side - 4))
                    (item.0 as NSString).draw(at: CGPoint(x: x + 4, y: y + 3), withAttributes: [
                        .font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.white
                    ])
                }
            }
            try sheet.pngData()?.write(to: URL(fileURLWithPath: folder).appending(path: "fx-\(category.rawValue).png"))
        }
    }

    private func image(_ texture: MTLTexture) throws -> UIImage {
        let row = texture.width * 4
        var bytes = [UInt8](repeating: 0, count: row * texture.height)
        texture.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, texture.width, texture.height),
                         mipmapLevel: 0)
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little)
        return UIImage(cgImage: try XCTUnwrap(CGImage(
            width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent)))
    }
}
