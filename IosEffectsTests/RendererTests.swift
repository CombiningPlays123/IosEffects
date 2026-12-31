import Metal
import XCTest
@testable import IosEffects

@MainActor
final class RendererTests: XCTestCase {
    private var renderer: Renderer!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
    }

    private func solid(_ hex: UInt32, size: Int = 40, x: Double = 20, y: Double = 20) -> Layer {
        Layer(name: "Solid", content: .solid(color: RGBA(hex: hex), width: size, height: size),
              transform: LayerTransform(anchorPoint: Vec3(x: Double(size) / 2, y: Double(size) / 2),
                                        position: Vec3(x: x, y: y)),
              inPoint: 0, outPoint: 1)
    }

    private func project(_ layers: Layer...) -> Project {
        var project = Project(name: "Test", settings: CompositionSettings(width: 40, height: 40, duration: 1))
        project.compositions[0].layers = layers
        return project
    }

    /// Red, green, blue and alpha of one pixel, 0...255.
    private func pixel(_ project: Project, x: Int = 20, y: Int = 20, time: Double = 0,
                       showsBackground: Bool = true) async throws -> [Int] {
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(
            of: project.mainCompositionID, in: project, at: time, scale: 1,
            showsBackground: showsBackground, using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        var bytes = [UInt8](repeating: 0, count: 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
        return [Int(bytes[2]), Int(bytes[1]), Int(bytes[0]), Int(bytes[3])]
    }

    private func assertClose(_ actual: [Int], _ expected: [Int], line: UInt = #line) {
        XCTAssertTrue(zip(actual, expected).allSatisfy { abs($0 - $1) <= 2 }, "\(actual) != \(expected)", line: line)
    }

    func testFullFrameSolidReachesEveryEdge() async throws {
        let p = project(solid(0x3366CC))
        for (x, y) in [(0, 0), (39, 0), (0, 39), (39, 39), (20, 20)] {
            assertClose(try await pixel(p, x: x, y: y), [0x33, 0x66, 0xCC, 255])
        }
    }

    func testLayersAreUprightAndInTheRightPlace() async throws {
        let p = project(solid(0xFF0000, size: 10, x: 5, y: 5))
        assertClose(try await pixel(p, x: 5, y: 5, showsBackground: false), [255, 0, 0, 255])
        assertClose(try await pixel(p, x: 5, y: 35, showsBackground: false), [0, 0, 0, 0])
    }

    func testTopLayerCoversAndOpacityMixes() async throws {
        var top = solid(0xFFFFFF)
        top.transform.opacity.setValue(50, at: 0)
        assertClose(try await pixel(project(top, solid(0x000000))), [128, 128, 128, 255])
        assertClose(try await pixel(project(solid(0x00FF00), solid(0xFF0000))), [0, 255, 0, 255])
    }

    func testBlendModes() async throws {
        // Each value is the mode's formula for 60% gray over 40% gray.
        let cases: [(BlendMode, Int)] = [
            (.multiply, 61), (.screen, 194), (.add, 255), (.difference, 51), (.darken, 102),
            (.lighten, 153), (.overlay, 122), (.hardLight, 133), (.linearBurn, 0), (.subtract, 0), (.divide, 170)
        ]
        for (mode, expected) in cases {
            var top = solid(0x999999)
            top.blendMode = mode
            let result = try await pixel(project(top, solid(0x666666)))
            XCTAssertEqual(result[0], expected, accuracy: 2, mode.title)
        }
    }

    func testHueKeepsBackdropLuminance() async throws {
        var top = solid(0xFF0000)
        top.blendMode = .color
        let result = try await pixel(project(top, solid(0x808080)))
        let luminance = 0.3 * Double(result[0]) + 0.59 * Double(result[1]) + 0.11 * Double(result[2])
        XCTAssertEqual(luminance, 128, accuracy: 3)
        XCTAssertGreaterThan(result[0], result[1])
    }

    func testSilhouetteCutsAHole() async throws {
        var top = solid(0xFFFFFF, size: 20)
        top.blendMode = .silhouetteAlpha
        let p = project(top, solid(0xFF0000))
        assertClose(try await pixel(p, showsBackground: false), [0, 0, 0, 0])
        assertClose(try await pixel(p, x: 2, y: 2, showsBackground: false), [255, 0, 0, 255])
    }

    func testVisibilitySoloAndTrimming() async throws {
        var top = solid(0xFF0000)
        let bottom = solid(0x00FF00)
        top.isVisible = false
        assertClose(try await pixel(project(top, bottom)), [0, 255, 0, 255])
        top.isVisible = true
        top.inPoint = 0.5
        assertClose(try await pixel(project(top, bottom)), [0, 255, 0, 255])
        assertClose(try await pixel(project(top, bottom), time: 0.5), [255, 0, 0, 255])
        var solo = bottom
        solo.isSolo = true
        assertClose(try await pixel(project(top, solo), time: 0.5), [0, 255, 0, 255])
    }

    func testPrecompLooksTheSameAsItsLayer() async throws {
        var p = project(solid(0x3366CC, size: 20))
        let before = try await pixel(p)
        p.precompose(p.compositions[0].layers[0].id, in: p.mainCompositionID)
        XCTAssertEqual(p.compositions.count, 2)
        assertClose(try await pixel(p), before)
    }

    func testCompositionContainingItselfStops() async throws {
        var p = project(solid(0x3366CC))
        var loop = solid(0)
        loop.content = .precomp(compositionID: p.mainCompositionID)
        p.compositions[0].layers.insert(loop, at: 0)
        _ = try await pixel(p)
    }

    func testMotionBlurSpreadsAMovingLayer() async throws {
        var moving = solid(0xFFFFFF, size: 10)
        moving.transform.position.insert(Keyframe(time: 0, value: Vec3(x: -580, y: 20)))
        moving.transform.position.insert(Keyframe(time: 1, value: Vec3(x: 620, y: 20)))
        let sharp = try await pixel(project(moving), time: 0.5, showsBackground: false)
        moving.hasMotionBlur = true
        let blurred = try await pixel(project(moving), time: 0.5, showsBackground: false)
        assertClose(sharp, [255, 255, 255, 255])
        XCTAssertGreaterThan(blurred[3], 60)
        XCTAssertLessThan(blurred[3], 200)
    }

    func testCloser3DLayerDrawsOnTopWhateverTheLayerOrder() async throws {
        var near = solid(0xFF0000)
        var far = solid(0x00FF00)
        near.transform.is3D = true
        far.transform.is3D = true
        far.transform.position.setValue(Vec3(x: 20, y: 20, z: 10), at: 0)
        assertClose(try await pixel(project(far, near)), [255, 0, 0, 255])
    }

    func testShapesAndTextDraw() async throws {
        var shape = solid(0)
        shape.content = .shape(ShapeContent(kind: .ellipse, width: 40, height: 40, fill: RGBA(hex: 0xFF8800)))
        assertClose(try await pixel(project(shape)), [255, 136, 0, 255])
        assertClose(try await pixel(project(shape), x: 1, y: 1, showsBackground: false), [0, 0, 0, 0])

        var text = solid(0)
        text.content = .text(TextContent(string: "█", fontSize: 60, color: .white))
        let size = try XCTUnwrap(text.content.intrinsicSize)
        text.transform.anchorPoint.setValue(Vec3(x: size.width / 2, y: size.height / 2), at: 0)
        assertClose(try await pixel(project(text)), [255, 255, 255, 255])
    }
}
