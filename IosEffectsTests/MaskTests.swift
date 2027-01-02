import Metal
import XCTest
@testable import IosEffects

@MainActor
final class MaskTests: XCTestCase {
    private var renderer: Renderer!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
    }

    private func solid(_ hex: UInt32, x: Double = 50, size: Int = 100) -> Layer {
        Layer(name: "Solid", content: .solid(color: RGBA(hex: hex), width: size, height: size),
              transform: LayerTransform(anchorPoint: Vec3(x: Double(size) / 2, y: Double(size) / 2),
                                        position: Vec3(x: x, y: 50)),
              inPoint: 0, outPoint: 1)
    }

    private func project(_ layers: [Layer]) -> Project {
        var project = Project(name: "Test", settings: CompositionSettings(width: 100, height: 100, duration: 1))
        project.compositions[0].layers = layers
        return project
    }

    private func render(_ layers: [Layer], time: Double = 0) async throws -> MTLTexture {
        let project = project(layers)
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(of: project.mainCompositionID, in: project, at: time, scale: 1,
                                                         showsBackground: true, using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        return texture
    }

    /// Green at some places across the middle of the frame.
    private func greens(_ layers: [Layer], at places: [Int], y: Int = 50) async throws -> [Int] {
        let texture = try await render(layers)
        let pixels = Gallery.pixels(texture)
        return places.map { Int(pixels[(y * texture.width + $0) * 4 + 1]) }
    }

    private func mask(_ x: Double, _ width: Double, _ mode: MaskMode = .add) -> Mask {
        var mask = Mask(name: "Mask", path: .rectangle(CGRect(x: x, y: 0, width: width, height: 100)))
        mask.mode = mode
        return mask
    }

    private func set(_ mask: inout Mask, _ id: String, _ value: Double) {
        mask.values[id] = .number(AnimatableProperty(value))
    }

    private func assertClose(_ actual: [Int], _ expected: [Int], within tolerance: Int = 3, line: UInt = #line) {
        XCTAssertTrue(zip(actual, expected).allSatisfy { abs($0 - $1) <= tolerance }, "\(actual) != \(expected)",
                      line: line)
    }

    func testModes() async throws {
        // Two masks that overlap in the middle: 20-60 and 40-80.
        let places = [10, 30, 50, 70, 90]
        let cases: [(MaskMode, MaskMode, [Int])] = [
            (.add, .add, [0, 255, 255, 255, 0]),
            (.add, .subtract, [0, 255, 0, 0, 0]),
            (.add, .intersect, [0, 0, 255, 0, 0]),
            (.add, .difference, [0, 255, 0, 255, 0]),
            (.add, .lighten, [0, 255, 255, 255, 0]),
            (.add, .darken, [0, 0, 255, 0, 0]),
            (.add, .none, [0, 255, 255, 0, 0]),
            (.subtract, .none, [255, 0, 0, 255, 255])
        ]
        for (first, second, expected) in cases {
            var layer = solid(0xFFFFFF)
            layer.masks = [mask(20, 40, first), mask(40, 40, second)]
            assertClose(try await greens([layer], at: places), expected)
        }
    }

    func testInvertOpacityAndExpansion() async throws {
        var layer = solid(0xFFFFFF)
        var inverted = mask(20, 40)
        inverted.isInverted = true
        layer.masks = [inverted]
        assertClose(try await greens([layer], at: [10, 40, 90]), [255, 0, 255])

        var faded = mask(20, 40)
        set(&faded, "opacity", 50)
        layer.masks = [faded]
        assertClose(try await greens([layer], at: [10, 40, 90]), [0, 128, 0])

        var wide = mask(20, 40)
        set(&wide, "expansion", 10)
        layer.masks = [wide]
        assertClose(try await greens([layer], at: [5, 15, 65, 75]), [0, 255, 255, 0])
        set(&wide, "expansion", -10)
        layer.masks = [wide]
        assertClose(try await greens([layer], at: [25, 40, 55]), [0, 255, 0])
    }

    func testFeatherIsCenteredOnTheEdge() async throws {
        var layer = solid(0xFFFFFF)
        var soft = Mask(name: "Mask", path: .rectangle(CGRect(x: 50, y: -200, width: 300, height: 500)))
        soft.values["feather"] = .point(AnimatableProperty(Vec3(x: 30, y: 0)))
        layer.masks = [soft]
        let values = try await greens([layer], at: [20, 45, 50, 55, 80])
        assertClose([values[0], values[4]], [0, 255], within: 12)
        assertClose([values[2]], [128], within: 12)
        XCTAssertLessThan(values[1], values[2])
        XCTAssertLessThan(values[2], values[3])
    }

    func testMasksComeBeforeEffectsAndCutAdjustmentLayers() async throws {
        var layer = solid(0xFFFFFF)
        layer.masks = [mask(0, 50)]
        layer.effects = [EffectInstance(.invert, layerSize: CGSize(width: 100, height: 100))]
        assertClose(try await greens([layer, solid(0x00FF00)], at: [25, 75]), [0, 255])

        var adjustment = Layer(name: "Adjustment", content: .adjustment,
                               transform: LayerTransform(anchorPoint: Vec3(x: 50, y: 50), position: Vec3(x: 50, y: 50)),
                               inPoint: 0, outPoint: 1)
        adjustment.effects = [EffectInstance(.invert, layerSize: CGSize(width: 100, height: 100))]
        adjustment.masks = [mask(0, 50)]
        assertClose(try await greens([adjustment, solid(0xFFFFFF)], at: [25, 75]), [0, 255])
    }

    func testTrackMattes() async throws {
        // The matte is bright on the left, dark in the middle and missing on the right.
        var bright = solid(0xFFFFFF, x: 20, size: 40)
        bright.masks = []
        let kinds: [(TrackMatte.Kind, [Int])] = [
            (.alpha, [255, 0]), (.alphaInverted, [0, 255]), (.luma, [255, 0]), (.lumaInverted, [0, 255])
        ]
        for (kind, expected) in kinds {
            var comp = project([solid(0xFFFFFF), bright]).compositions[0]
            comp.setMatte(TrackMatte(layerID: bright.id, kind: kind), of: comp.layers[0].id)
            XCTAssertFalse(comp.layers[1].isVisible)
            assertClose(try await greens(comp.layers, at: [20, 70]), expected)
        }
        let black = solid(0x000000, x: 20, size: 40)
        var layer = solid(0xFFFFFF)
        layer.matte = TrackMatte(layerID: black.id, kind: .luma)
        var hidden = black
        hidden.isVisible = false
        assertClose(try await greens([layer, hidden], at: [20, 70]), [0, 0])
    }

    func testMatteLoopsEnd() async throws {
        var a = solid(0xFFFFFF), b = solid(0xFFFFFF)
        a.matte = TrackMatte(layerID: b.id)
        b.matte = TrackMatte(layerID: a.id)
        assertClose(try await greens([a, b], at: [50]), [255])
    }

    func testDeletingAMatteLayerAndPrecomposing() {
        let source = solid(0xFFFFFF)
        var user = solid(0xFFFFFF)
        user.matte = TrackMatte(layerID: source.id)
        var project = project([user, source])
        let outer = project.precompose(user.id, in: project.mainCompositionID)
        XCTAssertEqual(project.compositions[0].layer(outer!)?.matte?.layerID, source.id)
        project.compositions[0].removeLayer(source.id)
        XCTAssertNil(project.compositions[0].layer(outer!)?.matte)
    }

    func testMasksAreSaved() throws {
        var layer = solid(0xFFFFFF)
        layer.masks = [mask(10, 20, .subtract)]
        layer.matte = TrackMatte(layerID: UUID(), kind: .lumaInverted)
        XCTAssertEqual(try JSONDecoder().decode(Layer.self, from: JSONEncoder().encode(layer)), layer)
    }

    func testGallery() async throws {
        var items: [(String, UIImage)] = []
        func add(_ name: String, _ change: (inout Layer) -> Void) async throws {
            var layer = solid(0xFFC857)
            change(&layer)
            items.append((name, try Gallery.image(try await render([layer, solid(0x2A4D9B)]))))
        }
        let circle = PathShape.ellipse(CGRect(x: 15, y: 15, width: 70, height: 70))
        for mode in MaskMode.allCases {
            try await add(mode.title) {
                $0.masks = [Mask(name: "1", path: circle)]
                var second = Mask(name: "2", path: .rectangle(CGRect(x: 50, y: 5, width: 45, height: 60)))
                second.mode = mode
                $0.masks.append(second)
            }
        }
        try await add("Feather") {
            var mask = Mask(name: "1", path: circle)
            mask.values["feather"] = .point(AnimatableProperty(Vec3(x: 30, y: 30)))
            $0.masks = [mask]
        }
        try await add("Uneven feather") {
            var mask = Mask(name: "1", path: circle)
            mask.values["feather"] = .point(AnimatableProperty(Vec3(x: 40, y: 0)))
            $0.masks = [mask]
        }
        try await add("Expansion") {
            var mask = Mask(name: "1", path: circle)
            mask.values["expansion"] = .number(AnimatableProperty(-15))
            $0.masks = [mask]
        }
        try Gallery.write("fx-masks", items)
    }
}
