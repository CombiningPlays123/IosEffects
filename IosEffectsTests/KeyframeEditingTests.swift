import XCTest
@testable import IosEffects

final class KeyframeEditingTests: XCTestCase {
    func testChangingValueOnlyAddsKeyframesWhenAnimated() {
        var p = AnimatableProperty(1.0)
        p.setValue(2, at: 1)
        XCTAssertFalse(p.isAnimated)
        XCTAssertEqual(p.baseValue, 2)

        p.setAnimated(true, at: 1)
        p.setValue(8, at: 2)
        p.setValue(9, at: 2)
        p.setValue(4, at: 0)
        XCTAssertEqual(p.keyframes.map(\.time), [0, 1, 2])
        XCTAssertEqual(p.keyframes.map(\.value), [4, 2, 9])
    }

    func testTurningAnimationOffKeepsCurrentValue() {
        var p = AnimatableProperty(0.0)
        p.setAnimated(true, at: 0)
        p.setValue(10, at: 1)
        p.setAnimated(false, at: 0.5)
        XCTAssertFalse(p.isAnimated)
        XCTAssertEqual(p.value(at: 3), 5, accuracy: 1e-9)
    }

    func testRetimingKeepsOrderAndReplacesCollisions() {
        var p = AnimatableProperty(0.0)
        for time in 0...2 { p.insert(Keyframe(time: Double(time), value: Double(time))) }
        p.updateKeyframe(p.keyframes[0].id) { $0.time = 1.5 }
        XCTAssertEqual(p.keyframes.map(\.value), [1, 0, 2])
        p.updateKeyframe(p.keyframes[0].id) { $0.time = 2 }
        XCTAssertEqual(p.keyframes.map(\.value), [0, 1])
    }

    func testRemovingEveryKeyframeKeepsFirstValue() {
        var p = AnimatableProperty(0.0)
        p.insert(Keyframe(time: 1, value: 6))
        p.insert(Keyframe(time: 2, value: 7))
        p.removeKeyframes(Set(p.keyframes.map(\.id)))
        XCTAssertEqual(p.value(at: 0), 6)
    }

    func testTimecode() {
        XCTAssertEqual(Timecode.string(at: 0, frameRate: 30), "0:00:00:00")
        XCTAssertEqual(Timecode.string(at: 3661.5, frameRate: 30), "1:01:01:15")
        for frame in 0..<600 {
            XCTAssertEqual(Timecode.frame(at: Double(frame) / 29.97, frameRate: 29.97), frame)
        }
    }
}
