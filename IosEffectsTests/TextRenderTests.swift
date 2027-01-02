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
        try Gallery.write("text-styles", pictures)
    }
}
