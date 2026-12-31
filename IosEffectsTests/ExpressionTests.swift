import XCTest
@testable import IosEffects

final class ExpressionTests: XCTestCase {
    private let context = ExpressionContext(time: 2, index: 3, seed: 42)

    private func run(_ source: String, on property: AnimatableProperty<Double> = AnimatableProperty(10.0),
                     at time: Double = 2) throws -> Double {
        var context = context
        context.time = time
        return try property.result(of: PropertyExpression(source: source, seed: 1), at: time, in: context)
    }

    private func assertFails(_ source: String, line: UInt = #line) {
        XCTAssertThrowsError(try run(source), source, line: line) {
            XCTAssertTrue($0 is ExpressionError, line: line)
        }
    }

    func testMath() throws {
        let cases: [(String, Double)] = [
            ("1 + 2 * 3", 7), ("(1 + 2) * 3", 9), ("10 - 4 - 3", 3), ("-2 * -3", 6), ("7 % 4", 3), ("--3", 3),
            ("1 < 2 ? 5 : 6", 5), ("1 > 2 ? 5 : 2 == 2 ? 8 : 9", 8), ("!0 && 3 >= 3", 1), (".5 * 4", 2),
            ("value + time * index", 16), ("Math.max(1, 9, 4)", 9), ("clamp(50, 0, 20)", 20),
            ("Math.round(Math.sin(Math.PI / 2) * 100)", 100), ("linear(time, 0, 4, 10, 30)", 20),
            ("ease(1, 0, 4, 0, 100)", 15.625), ("[4, 5, 6][1]", 5)
        ]
        for (source, expected) in cases { XCTAssertEqual(try run(source), expected, accuracy: 1e-9, source) }
    }

    func testVariablesLinesAndComments() throws {
        XCTAssertEqual(try run("let a = 4; // four\nvar b = a *\n 2\nb + 1"), 9)
        XCTAssertEqual(try run("x = max(\n 3,\n 5)\nx"), 5)
    }

    func testMistakesAreReportedNotCrashes() {
        for source in ["", "1 +", "(1", "foo", "foo(1)", "wiggle(1)", "1 2", "\"a\" * 2", "\"a\"", "1 / 0", "value[0]",
                       "[1, 2][5]", "[1][0.5]", "let", "#", "1.2.3", "loopOut(cycle)", "'open", "sqrt(-1)", "?", ")", "a.",
                       String(repeating: "(", count: 3000), String(repeating: "-", count: 3000),
                       String(repeating: "[", count: 3000), "1" + String(repeating: "[0]", count: 1000)] {
            assertFails(source)
        }
    }

    func testBrokenExpressionFallsBackToTheKeyframedValue() {
        var property = AnimatableProperty(7.0)
        property.expression = PropertyExpression(source: "nonsense(")
        XCTAssertEqual(property.value(at: 0, in: context), 7)
        property.expression = PropertyExpression(source: "99", isEnabled: false)
        XCTAssertEqual(property.value(at: 0, in: context), 7)
    }

    func testVectorsAcceptNumbersAndShorterLists() throws {
        let property = AnimatableProperty(Vec3(x: 1, y: 2, z: 3))
        func run(_ source: String) throws -> Vec3 {
            try property.result(of: PropertyExpression(source: source), at: 0, in: context)
        }
        XCTAssertEqual(try run("value * 2"), Vec3(x: 2, y: 4, z: 6))
        XCTAssertEqual(try run("value + [10, 20]"), Vec3(x: 11, y: 22, z: 3))
        XCTAssertEqual(try run("[value[1], value[0]]"), Vec3(x: 2, y: 1, z: 3))
    }

    func testWiggleIsRepeatableSmoothAndBounded() throws {
        let samples = try (0..<600).map { try run("wiggle(3, 50)", at: Double($0) / 60) }
        XCTAssertEqual(samples, try (0..<600).map { try run("wiggle(3, 50)", at: Double($0) / 60) })
        XCTAssertTrue(samples.allSatisfy { abs($0 - 10) <= 50 })
        XCTAssertGreaterThan(samples.max()! - samples.min()!, 40)
        for (a, b) in zip(samples, samples.dropFirst()) { XCTAssertLessThan(abs(a - b), 50 * 2 * 1.5 * 3 / 60 + 0.01) }
    }

    func testLoops() throws {
        var property = AnimatableProperty(0.0)
        property.insert(Keyframe(time: 1, value: 0))
        property.insert(Keyframe(time: 3, value: 20))
        let cases: [(String, Double, Double)] = [
            ("loopOut()", 2, 10), ("loopOut(\"cycle\")", 3.5, 5), ("loopOut('pingpong')", 3.5, 15),
            ("loopOut(“pingpong”)", 5.5, 5), ("loopOut('offset')", 5.5, 45), ("loopOut('continue')", 4, 30),
            ("loopIn('cycle')", 0.5, 15), ("loopIn('pingpong')", 0.5, 5), ("loopIn('continue')", 0, -10)
        ]
        for (source, time, expected) in cases {
            XCTAssertEqual(try run(source, on: property, at: time), expected, accuracy: 1e-6, "\(source) at \(time)")
        }
    }

    func testExpressionsMoveLayers() throws {
        var layer = Layer(name: "A", content: .null, transform: LayerTransform(anchorPoint: .zero, position: .zero),
                          inPoint: 0, outPoint: 9)
        layer.transform.position.expression = PropertyExpression(source: "[time * 10, index]")
        let composition = Composition(name: "C", settings: CompositionSettings(width: 100, height: 100), layers: [layer])
        let matrix = LayerGeometry(composition: composition, time: 3).screenMatrix(for: layer)
        XCTAssertEqual(PlaneProjection(matrix).toComposition(.zero), SIMD2(30, 1))
    }
}
