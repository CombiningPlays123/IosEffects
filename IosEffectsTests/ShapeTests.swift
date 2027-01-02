import Metal
import XCTest
@testable import IosEffects

@MainActor
final class ShapeTests: XCTestCase {
    private var renderer: Renderer!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
    }

    /// A shape layer in the middle of a 200 pixel frame.
    private func layer(_ items: [ShapeItem]) -> Layer {
        var layer = Layer(name: "Shape", content: .shape(ShapeContent(kind: .rectangle, width: 100, height: 100, fill: .white)),
                          transform: LayerTransform(anchorPoint: Vec3(x: 50, y: 50), position: Vec3(x: 100, y: 100)),
                          inPoint: 0, outPoint: 2)
        layer.shapes = items
        return layer
    }

    private func project(_ layers: [Layer]) -> Project {
        var project = Project(name: "Test", settings: CompositionSettings(width: 200, height: 200, duration: 2))
        project.compositions[0].layers = layers
        return project
    }

    private func render(_ layer: Layer, time: Double = 0) async throws -> MTLTexture {
        let project = project([layer])
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(of: project.mainCompositionID, in: project, at: time, scale: 1,
                                                         showsBackground: true, using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        return texture
    }

    private func color(_ texture: MTLTexture, _ x: Int, _ y: Int) -> [Int] {
        let pixels = Gallery.pixels(texture), start = (y * texture.width + x) * 4
        return [Int(pixels[start + 2]), Int(pixels[start + 1]), Int(pixels[start])]
    }

    private func drawing(_ items: [ShapeItem], time: Double = 0) -> ShapeDrawing {
        let layer = layer(items)
        let geometry = LayerGeometry(composition: project([layer]).compositions[0], time: time)
        return geometry.drawing(of: layer)!
    }

    private func number(_ value: Double) -> EffectValue { .number(AnimatableProperty(value)) }
    private func vector(_ x: Double, _ y: Double) -> EffectValue { .point(AnimatableProperty(Vec3(x: x, y: y))) }
    private func color(_ hex: UInt32) -> EffectValue { .color(AnimatableProperty(RGBA(hex: hex))) }

    private func assertClose(_ actual: [Int], _ expected: [Int], within tolerance: Int = 4, line: UInt = #line) {
        XCTAssertTrue(zip(actual, expected).allSatisfy { abs($0 - $1) <= tolerance }, "\(actual) != \(expected)",
                      line: line)
    }

    func testUnpackedShapesLookTheSame() async throws {
        for kind in ShapeContent.Kind.allCases {
            var plain = layer([])
            plain.content = .shape(ShapeContent(kind: kind, width: 100, height: 80, fill: RGBA(hex: 0xFF8800)))
            plain.transform.anchorPoint.setValue(Vec3(x: 50, y: 40), at: 0)
            plain.shapes = nil
            var unpacked = plain
            unpacked.unpackShape()
            let old = Gallery.pixels(try await render(plain)), new = Gallery.pixels(try await render(unpacked))
            let different = zip(old, new).filter { abs(Int($0) - Int($1)) > 100 }.count
            XCTAssertLessThan(different, 160, kind.title)
        }
    }

    func testFillAndStroke() async throws {
        let texture = try await render(layer([
            .rectangle(width: 80, height: 80),
            ShapeItem(.stroke, ["color": color(0x00FF00), "width": number(10)]),
            ShapeItem(.fill, ["color": color(0xFF0000)])
        ]))
        assertClose(color(texture, 100, 100), [255, 0, 0])
        assertClose(color(texture, 60, 100), [0, 255, 0])
        assertClose(color(texture, 50, 100), [0, 0, 0])
    }

    func testGradientRunsBetweenItsPoints() async throws {
        let texture = try await render(layer([
            .rectangle(width: 100, height: 100),
            ShapeItem(.gradientFill, ["start": vector(-50, 0), "end": vector(50, 0),
                                      "startColor": color(0x000000), "endColor": color(0xFFFFFF)])
        ]))
        assertClose(color(texture, 75, 100), [64, 64, 64], within: 6)
        assertClose(color(texture, 125, 100), [191, 191, 191], within: 6)
    }

    func testRepeaterMovesAndFadesCopies() async throws {
        let texture = try await render(layer([
            .rectangle(width: 20, height: 20), ShapeItem(.fill, ["color": color(0xFFFFFF)]),
            ShapeItem(.repeater, ["copies": number(3), "position": vector(40, 0), "endOpacity": number(0)])
        ]))
        assertClose(color(texture, 100, 100), [255, 255, 255])
        assertClose(color(texture, 120, 100), [0, 0, 0])
        assertClose(color(texture, 140, 100), [128, 128, 128])
        assertClose(color(texture, 180, 100), [0, 0, 0])
    }

    func testTrimTogetherAndInTurn() {
        func lengths(_ order: Int) -> [Double] {
            drawing([
                .rectangle(width: 100, height: 100), .rectangle(width: 100, height: 100),
                ShapeItem(.trim, ["end": number(50), "order": .choice(order)])
            ]).outlines.map { $0.reduce(0) { $0 + $1.length } }
        }
        XCTAssertEqual(lengths(0)[0], 200, accuracy: 0.1)
        XCTAssertEqual(lengths(0)[1], 200, accuracy: 0.1)
        XCTAssertEqual(lengths(1)[0], 400, accuracy: 0.1)
        XCTAssertEqual(lengths(1)[1], 0, accuracy: 0.1)
    }

    func testGroupsMoveTheirContents() throws {
        let group = ShapeItem(.group, ["position": vector(30, 0), "scale": vector(200, 100)],
                              items: [.rectangle(width: 20, height: 20), ShapeItem(.fill)])
        let box = try XCTUnwrap(drawing([group]).bounds)
        XCTAssertEqual(box.minX, 10, accuracy: 0.01)
        XCTAssertEqual(box.width, 40, accuracy: 0.01)
        XCTAssertEqual(box.height, 20, accuracy: 0.01)
    }

    func testOperatorsOnlyReachTheirOwnGroup() {
        let inner = ShapeItem(.group, items: [.rectangle(width: 100, height: 100), ShapeItem(.trim, ["end": number(0)]),
                                              ShapeItem(.fill)])
        let result = drawing([inner, .rectangle(width: 50, height: 50), ShapeItem(.fill)])
        XCTAssertEqual(result.outlines.map(\.count), [0, 1])
    }

    func testWiggleMovesSmoothlyAndRepeats() {
        let items: [ShapeItem] = [.rectangle(width: 100, height: 100), ShapeItem(.wiggle)]
        func corner(_ time: Double) -> Vec2 { drawing(items, time: time).outlines[0][0].points[0].position }
        XCTAssertEqual(corner(0.5), corner(0.5))
        XCTAssertNotEqual(corner(0.5), corner(1.2))
        XCTAssertLessThan((corner(0.5) - corner(0.51)).length, 3)
    }

    func testItemsCanBeAnimatedAndSaved() throws {
        var layer = layer([ShapeItem(.group, items: [.ellipse(width: 50, height: 50), ShapeItem(.trim)])])
        let trim = try XCTUnwrap(layer.shapes?.flattened.last)
        let key = EffectParameterKey(ownerID: trim.id, parameterID: "end")
        layer[number: key].insert(Keyframe(time: 0, value: 0))
        layer[number: key].insert(Keyframe(time: 1, value: 100))
        XCTAssertEqual(layer[number: key].value(at: 0.5), 50, accuracy: 0.001)
        XCTAssertNotNil(layer.property(key.propertyID))
        XCTAssertEqual(try JSONDecoder().decode(Layer.self, from: JSONEncoder().encode(layer)), layer)
    }

    func testShapeEditingInTheModel() throws {
        var items: [ShapeItem] = [ShapeItem(.group, items: [ShapeItem(.ellipse), ShapeItem(.fill)])]
        let ellipse = items[0].items[0].id
        items.withSiblings(of: ellipse) { siblings, index in siblings.swapAt(index, index + 1) }
        XCTAssertEqual(items[0].items.map(\.kind), [.fill, .ellipse])
        XCTAssertEqual(items.groups(around: ellipse)?.count, 1)
        items.remove(ellipse)
        XCTAssertEqual(items[0].items.map(\.kind), [.fill])
    }

    func testGallery() async throws {
        let paint = ShapeItem(.gradientFill, ["start": vector(-60, -60), "end": vector(60, 60)])
        let line = ShapeItem(.stroke, ["width": number(8), "cap": .choice(1), "join": .choice(1)])
        let star = ShapeItem.star(radius: 70)
        let samples: [(String, [ShapeItem])] = [
            ("Gradient", [star, paint]),
            ("Radial", [star, ShapeItem(.gradientFill, ["type": .choice(1), "start": vector(0, 0), "end": vector(70, 0)])]),
            ("Stroke", [star, line, paint]),
            ("Dashes", [star, ShapeItem(.stroke, ["width": number(8), "dash": number(12), "gap": number(8)])]),
            ("Gradient stroke", [star, ShapeItem(.gradientStroke, ["start": vector(-60, 0), "end": vector(60, 0)])]),
            ("Trim", [star, ShapeItem(.trim, ["start": number(20), "end": number(70)]), line]),
            ("Trim wrapped", [star, ShapeItem(.trim, ["end": number(50), "offset": number(270)]), line]),
            ("Round corners", [star, ShapeItem(.roundCorners, ["radius": number(20)]), paint]),
            ("Offset out", [star, ShapeItem(.offset, ["amount": number(15), "join": .choice(1)]), paint]),
            ("Offset in", [star, ShapeItem(.offset, ["amount": number(-10)]), paint]),
            ("Wiggle", [star, ShapeItem(.wiggle, ["size": number(15)]), paint]),
            ("Wiggle corners", [star, ShapeItem(.wiggle, ["size": number(15), "smooth": .toggle(false)]), line]),
            ("Repeater", [.star(radius: 20), paint, ShapeItem(.repeater, [
                "copies": number(8), "position": vector(0, 0), "anchor": vector(0, 60), "rotation": number(45)])]),
            ("Repeat and shrink", [.rectangle(width: 130, height: 130), line, ShapeItem(.repeater, [
                "copies": number(10), "position": vector(0, 0), "rotation": number(9), "scale": vector(85, 85)])]),
            ("Cut out", [.ellipse(width: 60, height: 60), .ellipse(width: 140, height: 140), ShapeItem(.fill, ["rule": .choice(1)])]),
            ("Polygon", [.star(radius: 70, points: 7, isPolygon: true), paint])
        ]
        var images: [(String, UIImage)] = []
        for (name, items) in samples { images.append((name, try Gallery.image(try await render(layer(items))))) }
        try Gallery.write("fx-shapes", images)
    }
}
