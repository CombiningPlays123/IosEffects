import Metal
import UIKit
import XCTest
@testable import IosEffects

@MainActor
final class TextRenderTests: XCTestCase {
    private var renderer: Renderer!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
    }

    // MARK: Helpers

    private func layer(_ string: String, size: Double = 100, _ change: (inout TextContent) -> Void = { _ in }) -> Layer {
        var content = TextContent(string: string, fontSize: size, color: .white)
        change(&content)
        let box = content.size
        return Layer(name: "Text", content: .text(content),
                     transform: LayerTransform(anchorPoint: Vec3(x: box.width / 2, y: box.height / 2),
                                               position: Vec3(x: 180, y: 180)), inPoint: 0, outPoint: 10)
    }

    private func render(_ layer: Layer, time: Double = 0, background: UInt32? = nil) async throws -> MTLTexture {
        var project = Project(name: "Text", settings: CompositionSettings(width: 360, height: 360, duration: 10))
        project.compositions[0].layers = [layer]
        if let background { project.compositions[0].settings.background = RGBA(hex: background) }
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(
            of: project.mainCompositionID, in: project, at: time, scale: 1, showsBackground: background != nil,
            using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        return texture
    }

    /// Total red, green, blue and alpha of a frame, each in whole pixels.
    private func totals(_ layer: Layer, time: Double = 0) async throws -> SIMD4<Double> {
        let bytes = Gallery.pixels(try await render(layer, time: time))
        var sum = SIMD4<Double>.zero
        for index in stride(from: 0, to: bytes.count, by: 4) {
            sum += SIMD4(Double(bytes[index + 2]), Double(bytes[index + 1]), Double(bytes[index]), Double(bytes[index + 3]))
        }
        return sum / 255
    }

    // MARK: Style

    func testStrokeAndFillColors() async throws {
        let plain = try await totals(layer("HE"))
        let stroked = try await totals(layer("HE") { $0.strokeWidth = 12; $0.strokeColor = RGBA(hex: 0xFF0000) })
        XCTAssertGreaterThan(stroked.w, plain.w * 1.2)
        // The fill sits on top, so its white survives.
        XCTAssertEqual(stroked.y, plain.y, accuracy: plain.y * 0.05)
        let hollow = try await totals(layer("HE") {
            $0.strokeWidth = 4
            $0.strokeColor = RGBA(hex: 0xFF0000)
            $0.hasFill = false
        })
        XCTAssertEqual(hollow.y, 0, accuracy: 1)
        XCTAssertGreaterThan(hollow.x, 100)
    }

    func testEffectsKeepLettersThatReachOutsideTheBox() async throws {
        let wide = layer("H", size: 120) { $0.strokeWidth = 60 }
        var inverted = wide
        inverted.effects = [EffectInstance(.invert, layerSize: CGSize(width: 10, height: 10))]
        let before = try await totals(wide), after = try await totals(inverted)
        XCTAssertEqual(before.w, after.w, accuracy: before.w * 0.02)
    }

    // MARK: Animators

    private func animator(_ id: String, _ value: EffectValue, _ selectors: TextSelector...) -> TextAnimator {
        TextAnimator(name: id, values: [id: value], selectors: selectors)
    }

    private func vector(_ x: Double, _ y: Double, _ z: Double = 0) -> EffectValue {
        .point(AnimatableProperty(Vec3(x: x, y: y, z: z)))
    }

    private func number(_ value: Double) -> EffectValue { .number(AnimatableProperty(value)) }

    /// Mean and largest difference between two frames, 0...255.
    private func difference(_ a: Layer, _ b: Layer) async throws -> (mean: Double, most: Int) {
        let first = Gallery.pixels(try await render(a)), second = Gallery.pixels(try await render(b))
        let gaps = zip(first, second).map { abs(Int($0) - Int($1)) }
        return (Double(gaps.reduce(0, +)) / Double(gaps.count), gaps.max() ?? 0)
    }

    func testCharactersLandWhereThePictureHasThem() async throws {
        let styles: [(inout TextContent) -> Void] = [
            { _ in }, { $0.strokeWidth = 8; $0.strokeColor = RGBA(hex: 0xFF0000) }, { $0.tracking = 80; $0.alignment = .left }
        ]
        for style in styles {
            let still = layer("Hey\nyou", size: 90, style)
            var animated = still
            animated.textAnimation.animators = [animator("position", vector(0, 0))]
            // Edges are smoothed slightly differently, so judge the gap against a real shift of half a pixel.
            var nudged = still
            nudged.transform.position.setValue(Vec3(x: 180.5, y: 180), at: 0)
            let shifted = try await difference(still, nudged)
            let home = try await centroid(still)
            for is3D in [false, true] {
                if is3D { animated.setPerCharacter3D(true) }
                let gap = try await difference(still, animated)
                XCTAssertLessThan(gap.mean, shifted.mean)
                let center = try await centroid(animated)
                XCTAssertEqual(center.x, home.x, accuracy: 0.1)
                XCTAssertEqual(center.y, home.y, accuracy: 0.1)
            }
        }
    }

    /// The middle of everything painted, weighted by coverage.
    private func centroid(_ layer: Layer) async throws -> SIMD2<Double> {
        let texture = try await render(layer)
        let bytes = Gallery.pixels(texture)
        var sum = SIMD2<Double>.zero, total = 0.0
        for y in 0..<texture.height {
            for x in 0..<texture.width {
                let alpha = Double(bytes[(y * texture.width + x) * 4 + 3])
                sum += SIMD2(Double(x), Double(y)) * alpha
                total += alpha
            }
        }
        return sum / total
    }

    func testEffectsFollowAnimatedText() async throws {
        for is3D in [false, true] {
            var plain = layer("Hey", size: 80)
            plain.textAnimation.animators = [animator("position", vector(0, 110)), animator("scale", vector(80, 80, 100))]
            if is3D {
                plain.setPerCharacter3D(true)
                plain.textAnimation.animators.append(animator("rotationY", number(40)))
            }
            var inverted = plain
            inverted.effects = [EffectInstance(.invert, layerSize: .zero)]
            let before = try await totals(plain), after = try await totals(inverted)
            XCTAssertGreaterThan(before.w, 1000)
            XCTAssertEqual(before.w, after.w, accuracy: before.w * 0.03, "3D: \(is3D)")
            XCTAssertLessThan(after.x, before.x * 0.05)
        }
    }

    func testBlurSpreadsLettersWithoutLosingAny() async throws {
        var text = layer("HI", size: 120)
        let sharp = try await totals(text)
        for blur in [6.0, 40.0] {
            text.textAnimation.animators = [animator("blur", number(blur))]
            let soft = try await totals(text)
            XCTAssertEqual(soft.w, sharp.w, accuracy: sharp.w * 0.06, "blur \(blur)")
        }
    }

    func testFadedLayerKeepsOverlappingLettersSolid() async throws {
        var text = layer("OO", size: 150)
        text.textAnimation.animators = [animator("tracking", number(-400))]
        let solid = try await totals(text)
        text.transform.opacity.setValue(50, at: 0)
        let faded = try await totals(text)
        XCTAssertEqual(faded.w, solid.w / 2, accuracy: solid.w * 0.01)
    }

    func testMotionBlurOnCharacters() async throws {
        var text = layer("HI", size: 100)
        var position = AnimatableProperty(Vec3.zero)
        position.insert(Keyframe(time: 0, value: Vec3(x: -60, y: 0)))
        position.insert(Keyframe(time: 0.1, value: Vec3(x: 60, y: 0)))
        text.textAnimation.animators = [animator("position", .point(position))]
        let sharp = try await totals(text, time: 0.05)
        text.hasMotionBlur = true
        let blurred = try await totals(text, time: 0.05)
        XCTAssertEqual(blurred.w, sharp.w, accuracy: sharp.w * 0.03)
        let bytes = Gallery.pixels(try await render(text, time: 0.05))
        let partial = stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 20 && bytes[$0] < 235 }.count
        XCTAssertGreaterThan(partial, 3000)
    }

    func testAnimatorPictures() async throws {
        func selector(_ kind: TextSelector.Kind, _ numbers: [String: Double] = [:],
                      _ choices: [String: Int] = [:]) -> TextSelector {
            TextSelector(kind: kind, values: numbers.mapValues(number).merging(choices.mapValues { .choice($0) }) { a, _ in a })
        }
        let ramp = selector(.range, [:], ["shape": TextSelector.Shape.rampUp.rawValue])
        func text(_ is3D: Bool = false, _ animators: TextAnimator...) -> Layer {
            var layer = layer("Motion", size: 84)
            layer.textAnimation.animators = animators
            if is3D { layer.setPerCharacter3D(true) }
            return layer
        }
        var wordPivot = layer("Two\nlines", size: 90)
        wordPivot.textAnimation.animators = [animator("rotation", number(20))]
        wordPivot.textAnimation.pivot = .word
        var emoji = layer("A🌈B", size: 100) { $0.strokeWidth = 8; $0.strokeColor = RGBA(hex: 0x2B59C3) }
        emoji.textAnimation.animators = [animator("rotation", number(40), ramp)]
        var glowing = text(true, animator("rotationY", number(60), ramp))
        glowing.effects = [EffectInstance(.deepGlow, layerSize: glowing.content.intrinsicSize ?? .zero)]
        let samples: [(String, Layer)] = [
            ("Position ramp", text(false, animator("position", vector(0, -100), ramp))),
            ("Scale ramp", text(false, animator("scale", vector(20, 20), ramp))),
            ("Rotation ramp", text(false, animator("rotation", number(90), ramp))),
            ("Opacity ramp", text(false, animator("opacity", number(0), ramp))),
            ("Color ramp", text(false, animator("fillColor", .color(AnimatableProperty(RGBA(hex: 0xFF3B30))), ramp))),
            ("Blur ramp", text(false, animator("blur", number(50), ramp))),
            ("Skew", text(false, animator("skew", number(30)))),
            ("Wiggle", text(false, animator("position", vector(40, 90), selector(.wiggly, ["correlation": 0])))),
            ("Smooth bump", text(false, animator("position", vector(0, -90),
                                                 selector(.range, [:], ["shape": TextSelector.Shape.smooth.rawValue])))),
            ("3D Y rotation", text(true, animator("rotationY", number(90), ramp))),
            ("3D X rotation", text(true, animator("rotationX", number(80), ramp))),
            ("3D depth", text(true, animator("position", vector(0, 0, 900), ramp))),
            ("Word pivot", wordPivot), ("Emoji and stroke", emoji), ("3D with Deep Glow", glowing)
        ]
        var pictures: [(String, UIImage)] = []
        for (title, layer) in samples {
            let texture = try await render(layer, background: 0x30343C)
            pictures.append((title, try Gallery.image(texture)))
        }
        try Gallery.write("fx-text-animators", pictures)
    }

    // MARK: Presets

    func testPresetsStartAndEndCleanly() async throws {
        XCTAssertGreaterThanOrEqual(BuiltInTextPresets.all.count, 20)
        XCTAssertEqual(Set(BuiltInTextPresets.all.map(\.name)).count, BuiltInTextPresets.all.count)
        var pictures: [(String, UIImage)] = []
        for preset in BuiltInTextPresets.all {
            let still = layer("Make\nit move", size: 70)
            var text = still
            text.apply(preset, at: 1)
            let plain = try await totals(still), before = try await totals(text, time: 1)
            let after = try await totals(text, time: 4)
            switch preset.group {
            case .entrance:
                XCTAssertLessThan(before.w, plain.w * 0.35, "\(preset.name) starts hidden")
                XCTAssertEqual(after.w, plain.w, accuracy: plain.w * 0.01, "\(preset.name) ends in place")
            case .exit:
                XCTAssertEqual(before.w, plain.w, accuracy: plain.w * 0.01, "\(preset.name) starts in place")
                XCTAssertEqual(after.w, 0, accuracy: 1, "\(preset.name) ends hidden")
            case .loop:
                XCTAssertGreaterThan(after.w, plain.w * 0.2, "\(preset.name) keeps going")
                let now = Gallery.pixels(try await render(text, time: 4))
                let later = Gallery.pixels(try await render(text, time: 4.35))
                XCTAssertNotEqual(now, later, "\(preset.name) keeps moving")
            }
            for time in [1.35, 1.75] {
                let texture = try await render(text, time: time, background: 0x30343C)
                pictures.append((preset.name, try Gallery.image(texture)))
            }
        }
        try Gallery.write("fx-text-presets", pictures, columns: 8)
    }

    func testPresetsFitTheTextSize() throws {
        let preset = try XCTUnwrap(BuiltInTextPresets.all.first { $0.name == "Rise Up" })
        let made = preset.makeAnimators(fontSize: 200, at: 3)[0]
        guard case .point(let position) = made.values["position"], case .number(let offset) = made.selectors[0].values["offset"]
        else { return XCTFail("Values changed type") }
        XCTAssertEqual(position.baseValue, Vec3(x: 0, y: 180, z: 0))
        XCTAssertEqual(offset.keyframes.map(\.time), [3, 4.2])
        XCTAssertEqual(offset.keyframes.map(\.value), [-50, 100])
        XCTAssertNotEqual(made.selectors[0].id, preset.animators[0].selectors[0].id)
    }

    // MARK: Pictures

    func testTypeStyles() async throws {
        let paragraph = "Motion graphics made entirely on a phone, one layer at a time."
        let samples: [(String, Layer)] = [
            ("Standard", layer("Hello", size: 90)),
            ("Rounded heavy", layer("Hello", size: 90) { $0.font = "system.rounded.heavy" }),
            ("Serif", layer("Hello", size: 90) { $0.font = "system.serif.regular" }),
            ("Snell, overhang", layer("fjord", size: 110) { $0.font = "SnellRoundhand-Bold" }),
            ("Stroke behind", layer("Hello", size: 90) { $0.strokeWidth = 14; $0.strokeColor = RGBA(hex: 0xD6336C) }),
            ("Stroke on top", layer("Hello", size: 90) {
                $0.strokeWidth = 5
                $0.strokeColor = RGBA(hex: 0xD6336C)
                $0.isStrokeOnTop = true
            }),
            ("Outline only", layer("Hello", size: 90) { $0.strokeWidth = 3; $0.strokeColor = .white; $0.hasFill = false }),
            ("Tracking 300", layer("Hello", size: 60) { $0.tracking = 300 }),
            ("Left box", layer(paragraph, size: 30) { $0.box = Vec2(x: 300, y: 260); $0.alignment = .left }),
            ("Centered box", layer(paragraph, size: 30) { $0.box = Vec2(x: 300, y: 260) }),
            ("Justified box", layer(paragraph, size: 30) { $0.box = Vec2(x: 300, y: 260); $0.alignment = .justified }),
            ("Cut off, leading 60", layer(paragraph, size: 30) { $0.box = Vec2(x: 300, y: 160); $0.leading = 60 }),
            ("Emoji", layer("Hi 👋🏽🌈", size: 80) { $0.strokeWidth = 6; $0.strokeColor = RGBA(hex: 0x2B59C3) }),
            ("Arabic", layer("مرحبا", size: 110)),
            ("Japanese", layer("動画編集", size: 80)),
            ("Right, three lines", layer("One\nThree\nFifteen", size: 60) { $0.alignment = .right })
        ]
        var pictures: [(String, UIImage)] = []
        for (title, layer) in samples {
            let texture = try await render(layer, background: 0x30343C)
            pictures.append((title, try Gallery.image(texture)))
        }
        try Gallery.write("fx-text-styles", pictures)
    }
}
