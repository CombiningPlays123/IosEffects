import simd
import XCTest
@testable import IosEffects

final class TextAnimatorTests: XCTestCase {
    private func values(_ range: RangeSelection, count: Int = 4) -> [Double] {
        (0..<count).map { range.value(unit: $0, of: count) }
    }

    private func assertEqual(_ actual: [Double], _ expected: [Double], line: UInt = #line) {
        XCTAssertEqual(actual.count, expected.count, line: line)
        for (a, b) in zip(actual, expected) { XCTAssertEqual(a, b, accuracy: 1e-6, "\(actual)", line: line) }
    }

    private func layer(_ string: String, _ animators: TextAnimator...) -> Layer {
        let content = TextContent(string: string, fontSize: 100, color: .white)
        var layer = Layer(name: "Text", content: .text(content),
                          transform: LayerTransform(anchorPoint: .zero, position: .zero), inPoint: 0, outPoint: 10)
        layer.textAnimation.animators = animators
        return layer
    }

    private func animator(_ id: String, _ value: EffectValue, _ selectors: TextSelector...) -> TextAnimator {
        TextAnimator(name: id, values: [id: value], selectors: selectors)
    }

    private func number(_ value: Double) -> EffectValue { .number(AnimatableProperty(value)) }
    private func vector(_ x: Double, _ y: Double, _ z: Double = 0) -> EffectValue {
        .point(AnimatableProperty(Vec3(x: x, y: y, z: z)))
    }

    private func poses(_ layer: Layer, time: Double = 0) -> [CharacterPose] {
        guard case .text(let content) = layer.content else { return [] }
        let composition = Composition(name: "Test", settings: CompositionSettings(width: 400, height: 400),
                                      layers: [layer])
        return layer.textAnimation.poses(of: TextLayout.layout(for: content), content: content, layer: layer,
                                         geometry: LayerGeometry(composition: composition, time: time))
    }

    /// Where a pose moves its own pivot.
    private func moved(_ pose: CharacterPose) -> SIMD3<Double> {
        let point = pose.matrix * SIMD4(pose.pivot, 1)
        return SIMD3(point.x, point.y, point.z) - pose.pivot
    }

    // MARK: Range selector

    func testSquareCoversPartOfACharacter() {
        assertEqual(values(RangeSelection(start: 0, end: 1)), [1, 1, 1, 1])
        assertEqual(values(RangeSelection(start: 0.25, end: 0.625)), [0, 1, 0.5, 0])
        assertEqual(values(RangeSelection(start: 0.625, end: 0.25)), [0, 1, 0.5, 0])
        assertEqual(values(RangeSelection(start: 0.25, end: 0.6, smoothness: 0)), [0, 1, 0, 0])
        assertEqual(values(RangeSelection(start: 0.5, end: 0.5)), [0, 0, 0, 0])
    }

    func testRampsAndPeaks() {
        assertEqual(values(RangeSelection(start: 0, end: 1, shape: .rampUp)), [0.125, 0.375, 0.625, 0.875])
        assertEqual(values(RangeSelection(start: 0, end: 1, shape: .rampDown)), [0.875, 0.625, 0.375, 0.125])
        assertEqual(values(RangeSelection(start: 0, end: 1, shape: .triangle)), [0.25, 0.75, 0.75, 0.25])
        // Past either end, ramps hold their last value and peaks are off.
        assertEqual(values(RangeSelection(start: -1, end: 0, shape: .rampUp)), [1, 1, 1, 1])
        assertEqual(values(RangeSelection(start: 1, end: 2, shape: .rampUp)), [0, 0, 0, 0])
        assertEqual(values(RangeSelection(start: -1, end: 0, shape: .smooth)), [0, 0, 0, 0])
        let round = values(RangeSelection(start: 0, end: 1, shape: .round))
        XCTAssertGreaterThan(round[0], 0.6)
        XCTAssertGreaterThan(round[1], round[0])
    }

    func testEase() {
        let plain = RangeSelection(start: 0, end: 1, shape: .rampUp)
        var eased = plain
        eased.easeLow = 1
        XCTAssertLessThan(values(eased)[0], values(plain)[0])
        eased.easeLow = -1
        XCTAssertGreaterThan(values(eased)[0], values(plain)[0])
    }

    func testShuffleIsRepeatable() {
        let order = RangeSelection.shuffledOrder(count: 20, seed: 4)
        XCTAssertEqual(order.sorted(), Array(0..<20))
        XCTAssertEqual(order, RangeSelection.shuffledOrder(count: 20, seed: 4))
        XCTAssertNotEqual(order, RangeSelection.shuffledOrder(count: 20, seed: 5))
        XCTAssertEqual(RangeSelection.shuffledOrder(count: 0, seed: 1), [])
    }

    func testUnits() {
        let layout = TextLayout.layout(for: TextContent(string: "ab cd\ne", fontSize: 50, color: .white))
        func units(_ basis: TextSelector.Basis) -> TextUnits { TextUnits(layout, basis: basis) }
        XCTAssertEqual(units(.characters).count, 6)
        XCTAssertEqual(units(.charactersWithoutSpaces).indices, [0, 1, nil, 2, 3, 4])
        XCTAssertEqual(units(.words).count, 3)
        XCTAssertEqual(units(.lines).indices, [0, 0, 0, 0, 0, 1])
    }

    func testCountingUnits() {
        var selector = TextSelector(kind: .range)
        selector.values = ["units": .choice(1), "start": number(1), "end": number(2)]
        let result = poses(layer("ABCD", animator("position", vector(0, 50), selector)))
        assertEqual(result.map { moved($0).y }, [0, 50, 0, 0])
    }

    // MARK: Wiggly selector

    func testWiggle() {
        var wiggle = WigglySelection(minimum: -0.5, maximum: 1, phase: 0.3, correlation: 0, seed: 9)
        let apart = (0..<50).map { wiggle.value(unit: $0) }
        XCTAssertTrue(apart.allSatisfy { $0.min() >= -0.5 && $0.max() <= 1 })
        XCTAssertGreaterThan(Set(apart.map(\.x)).count, 45)
        XCTAssertNotEqual(apart[0].x, apart[0].y)
        wiggle.isLocked = true
        XCTAssertEqual(wiggle.value(unit: 3).x, wiggle.value(unit: 3).z)
        wiggle.correlation = 1
        XCTAssertEqual(wiggle.value(unit: 0), wiggle.value(unit: 30))
        let before = wiggle.value(unit: 0)
        wiggle.phase = 1.7
        XCTAssertNotEqual(before, wiggle.value(unit: 0))
    }

    func testWiggleStaysInsideTheRange() {
        var range = TextSelector(kind: .range)
        range.values["end"] = number(50)
        let result = poses(layer("ABCD", animator("position", vector(100, 100), range, TextSelector(kind: .wiggly))),
                           time: 0.4)
        XCTAssertNotEqual(moved(result[0]).x, 0)
        XCTAssertNotEqual(moved(result[0]).x, moved(result[0]).y)
        XCTAssertEqual(moved(result[3]), .zero)
    }

    func testModes() {
        let a = SIMD3<Double>(repeating: 0.75), b = SIMD3<Double>(repeating: 0.5)
        func result(_ mode: TextSelector.Mode) -> Double { mode.combine(a, b).x }
        XCTAssertEqual(TextSelector.Mode.allCases.map(result), [1, 0.25, 0.375, 0.5, 0.75, 0.25])
    }

    // MARK: Animators

    func testAnimatorsAddUpAndScaleAroundThePivot() throws {
        let p = poses(layer("AB", animator("position", vector(10, 0)), animator("position", vector(5, -20)),
                            animator("scale", vector(200, 50))))
        XCTAssertEqual(moved(p[0]), SIMD3(15, -20, 0))
        let corner = p[0].matrix * SIMD4(p[0].pivot + SIMD3(10, 10, 0), 1)
        XCTAssertEqual(corner.x, p[0].pivot.x + 15 + 20, accuracy: 1e-6)
        XCTAssertEqual(corner.y, p[0].pivot.y - 20 + 5, accuracy: 1e-6)
    }

    func testOpacityColorAndHiddenCharacters() {
        var half = TextSelector(kind: .range)
        half.values["amount"] = number(50)
        let red = EffectValue.color(AnimatableProperty(RGBA(hex: 0xFF0000)))
        let p = poses(layer("A B", animator("opacity", number(0), half), animator("fillColor", red, half)))
        XCTAssertEqual(p.map(\.index), [0, 2])
        XCTAssertEqual(p[0].opacity, 0.5, accuracy: 1e-9)
        XCTAssertEqual(p[0].fill.g, 0.5, accuracy: 1e-9)
        XCTAssertTrue(poses(layer("AB", animator("opacity", number(0)))).isEmpty)
    }

    func testTrackingKeepsTheLineCentered() {
        let p = poses(layer("ABC", animator("tracking", number(1000))))
        assertEqual(p.map { moved($0).x }, [-100, 0, 100])
        let plain = poses(layer("ABC", animator("position", vector(0, 0))))
        XCTAssertEqual(p[0].pivot.x - plain[0].pivot.x, -100, accuracy: 1e-6)
        XCTAssertEqual(p[1].pivot.x - plain[1].pivot.x, 0, accuracy: 1e-6)
        XCTAssertEqual(p[2].pivot.x - plain[2].pivot.x, 100, accuracy: 1e-6)
    }

    func testPivotGroups() {
        var text = layer("AB CD", animator("rotation", number(90)))
        XCTAssertEqual(Set(poses(text).map(\.pivot.x)).count, 4)
        text.textAnimation.pivot = .word
        XCTAssertEqual(Set(poses(text).map(\.pivot.x)).count, 2)
        text.textAnimation.pivot = .all
        XCTAssertEqual(Set(poses(text).map(\.pivot.x)).count, 1)
    }

    func testDepthNeedsPerCharacter3D() {
        var text = layer("A", animator("position", vector(0, 0, 300)))
        XCTAssertEqual(moved(poses(text)[0]).z, 0)
        text.setPerCharacter3D(true)
        XCTAssertTrue(text.transform.is3D)
        XCTAssertEqual(moved(poses(text)[0]).z, 300)
    }

    func testKeyframesAndTimeline() throws {
        var start = AnimatableProperty(0.0)
        start.insert(Keyframe(time: 0, value: 0))
        start.insert(Keyframe(time: 1, value: 100))
        var selector = TextSelector(kind: .range)
        selector.values["start"] = .number(start)
        var text = layer("ABCD", animator("opacity", number(0), selector))
        XCTAssertEqual(poses(text, time: 0).count, 0)
        XCTAssertEqual(poses(text, time: 0.5).map(\.index), [0, 1])
        XCTAssertEqual(poses(text, time: 1).count, 4)

        let property = try XCTUnwrap(text.timelineProperties.last)
        XCTAssertEqual(property.title, "opacity Range: Start")
        property.setValue(40, component: 0, in: &text, at: 1)
        XCTAssertEqual(text.property(property.id)?.values(in: text, at: 1), [40])
    }

    func testSaving() throws {
        var text = layer("Hi", animator("scale", vector(10, 20, 30), TextSelector(kind: .range), TextSelector(kind: .wiggly)))
        text.setPerCharacter3D(true)
        let data = try JSONEncoder().encode(text)
        XCTAssertEqual(try JSONDecoder().decode(Layer.self, from: data), text)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["textAnimation"] = nil
        let old = try JSONDecoder().decode(Layer.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(old.textAnimation.isActive)
    }
}
