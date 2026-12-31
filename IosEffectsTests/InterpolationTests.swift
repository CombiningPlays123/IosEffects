import XCTest
@testable import IosEffects

final class InterpolationTests: XCTestCase {
    private func property(_ keyframes: Keyframe<Double>...) -> AnimatableProperty<Double> {
        var property = AnimatableProperty(0.0)
        keyframes.forEach { property.insert($0) }
        return property
    }

    private func eased(_ time: Double, _ value: Double) -> Keyframe<Double> {
        var keyframe = Keyframe(time: time, value: value)
        keyframe.applyEasyEase()
        return keyframe
    }

    func testStaticPropertyIgnoresTime() {
        XCTAssertEqual(AnimatableProperty(7.0).value(at: 123), 7)
    }

    func testLinearInterpolationAndClampingOutsideKeyframes() {
        let p = property(Keyframe(time: 1, value: 10), Keyframe(time: 3, value: 30))
        XCTAssertEqual(p.value(at: 0), 10)
        XCTAssertEqual(p.value(at: 1.5), 15, accuracy: 1e-9)
        XCTAssertEqual(p.value(at: 2), 20, accuracy: 1e-9)
        XCTAssertEqual(p.value(at: 9), 30)
    }

    func testHoldKeepsValueUntilNextKeyframe() {
        let p = property(Keyframe(time: 0, value: 1, interpolation: .hold), Keyframe(time: 1, value: 5))
        XCTAssertEqual(p.value(at: 0.999), 1)
        XCTAssertEqual(p.value(at: 1), 5)
    }

    func testEasyEaseMatchesSmoothCurve() {
        // With zero speed and one-third influence the curve is exactly 3t² - 2t³.
        let p = property(eased(0, 0), eased(2, 100))
        for t in stride(from: 0.0, through: 1.0, by: 0.125) {
            XCTAssertEqual(p.value(at: t * 2), 100 * (3 * t * t - 2 * t * t * t), accuracy: 1e-6)
        }
    }

    func testEasyEaseOnlyInStartsAtFullSpeed() {
        var end = Keyframe(time: 1, value: 100.0)
        end.applyEasyEase(in: true, out: false)
        let p = property(Keyframe(time: 0, value: 0), end)
        XCTAssertGreaterThan(p.value(at: 0.5), 50)
        XCTAssertEqual((p.value(at: 1) - p.value(at: 0.999)) / 0.001, 0, accuracy: 1)
    }

    func testHandleSpeedSetsStartingSlope() {
        var start = eased(0, 0)
        start.easeOut = [TemporalEase(speed: 300, influence: 0.5)]
        let p = property(start, eased(1, 100))
        XCTAssertEqual(p.value(at: 0.0001) / 0.0001, 300, accuracy: 1)
    }

    func testHandlesCanOvershoot() {
        var end = eased(1, 100)
        end.easeIn = [TemporalEase(speed: -400, influence: 0.5)]
        XCTAssertGreaterThan(property(eased(0, 0), end).value(at: 0.8), 100)
    }

    func testBezierSolverInvertsCurve() {
        for (x1, x2) in [(1.0 / 3, 2.0 / 3), (0.0, 1.0), (1.0, 0.0), (0.9, 0.1), (0.0, 0.0), (1.0, 1.0)] {
            for x in stride(from: 0.0, through: 1.0, by: 0.05) {
                let u = CubicBezier.solve(x: x, x1: x1, x2: x2)
                XCTAssertEqual(CubicBezier.evaluate(0, x1, x2, 1, at: u), x, accuracy: 1e-9)
            }
        }
    }

    func testStraightMotionPath() {
        var p = AnimatableProperty(Vec3.zero, isSpatial: true)
        p.insert(Keyframe(time: 0, value: .zero))
        p.insert(Keyframe(time: 1, value: Vec3(x: 30, y: 40)))
        XCTAssertEqual(p.value(at: 0.5), Vec3(x: 15, y: 20))
    }

    func testCurvedMotionPathMovesAtConstantSpeed() {
        var start = Keyframe(time: 0, value: Vec3.zero)
        start.tangentOut = Vec3(x: 0, y: 200)
        var end = Keyframe(time: 1, value: Vec3(x: 100, y: 0))
        end.tangentIn = Vec3(x: 10, y: 0)
        var p = AnimatableProperty(Vec3.zero, isSpatial: true)
        p.insert(start)
        p.insert(end)

        let points = (0...20).map { p.value(at: Double($0) / 20) }
        let steps = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        let average = steps.reduce(0, +) / Double(steps.count)
        for step in steps { XCTAssertEqual(step, average, accuracy: average * 0.05) }
        XCTAssertGreaterThan(points[10].y, 20)
        XCTAssertEqual(points[20], Vec3(x: 100, y: 0))
    }
}
