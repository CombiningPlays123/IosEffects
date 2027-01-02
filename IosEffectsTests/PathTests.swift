import XCTest
@testable import IosEffects

final class PathTests: XCTestCase {
    private let square = PathShape.rectangle(CGRect(x: 0, y: 0, width: 100, height: 100))

    func testOutlinesBlendIntoEachOther() {
        var property = AnimatableProperty(square)
        property.insert(Keyframe(time: 0, value: square))
        property.insert(Keyframe(time: 2, value: square.moved(by: Vec2(x: 40, y: 0))))
        XCTAssertEqual(property.value(at: 1).points[0].position.x, 20, accuracy: 0.001)
        XCTAssertEqual(property.value(at: 2).points[1].position.x, 140, accuracy: 0.001)
    }

    func testDifferentPointCountsBlend() {
        let triangle = PathShape(points: [PathPoint(0, 0), PathPoint(100, 0), PathPoint(50, 100)])
        let middle = PathShape.blend(triangle, square, 0.5)
        XCTAssertEqual(middle.points.count, 4)
        XCTAssertEqual(PathShape.blend(triangle, square, 0).cgPath.boundingBoxOfPath, triangle.cgPath.boundingBoxOfPath)
    }

    func testComponentsRoundTrip() {
        let ellipse = PathShape.ellipse(CGRect(x: 10, y: 20, width: 30, height: 40))
        XCTAssertEqual(PathShape(components: ellipse.components), ellipse)
        XCTAssertTrue(PathShape.accepts(componentCount: ellipse.components.count))
        XCTAssertFalse(PathShape.accepts(componentCount: 3))
    }

    func testEllipseIsRoundAndTheRightLength() {
        let circle = PathShape.ellipse(CGRect(x: -50, y: -50, width: 100, height: 100))
        for segment in circle.segments { XCTAssertEqual(segment.point(at: 0.5).length, 50, accuracy: 0.05) }
        XCTAssertEqual(circle.length, 100 * .pi, accuracy: 1)
    }

    func testInsertingAPointKeepsTheOutline() {
        var circle = PathShape.ellipse(CGRect(x: -50, y: -50, width: 100, height: 100))
        let before = circle.length
        circle.insertPoint(onSegment: 3, at: 0.3)
        XCTAssertEqual(circle.points.count, 5)
        XCTAssertEqual(circle.length, before, accuracy: 0.2)
    }

    func testTrimKeepsPartOfTheOutline() {
        let quarter = square.trimmed(from: 0, to: 0.25)
        XCTAssertEqual(quarter.count, 1)
        XCTAssertEqual(quarter[0].length, 100, accuracy: 0.01)
        XCTAssertFalse(quarter[0].isClosed)
        // Runs through the first point without a break.
        let wrapped = square.trimmed(from: 0.9, to: 1.1)
        XCTAssertEqual(wrapped.count, 1)
        XCTAssertEqual(wrapped[0].length, 80, accuracy: 0.01)
        XCTAssertEqual(square.trimmed(from: 0.3, to: 0.3), [])
        XCTAssertEqual(square.trimmed(from: 0, to: 1), [square])
    }

    func testTrimOnAnOpenLineStartsAgain() {
        let line = PathShape(points: [PathPoint(0, 0), PathPoint(100, 0)], isClosed: false)
        let pieces = line.trimmed(from: 0.8, to: 1.2)
        XCTAssertEqual(pieces.map(\.length).reduce(0, +), 40, accuracy: 0.01)
        XCTAssertEqual(pieces.count, 2)
    }

    func testRoundCorners() {
        let round = square.roundingCorners(radius: 20)
        XCTAssertEqual(round.length, 4 * 60 + 40 * .pi, accuracy: 0.5)
        // As round as it gets: a circle.
        XCTAssertEqual(square.roundingCorners(radius: 500).length, 100 * .pi, accuracy: 0.5)
    }

    func testOffsetGrowsAndShrinks() {
        let grown = PathShape.offset([square], by: 10, join: .miter)
        XCTAssertEqual(grown.first?.cgPath.boundingBoxOfPath.width ?? 0, 120, accuracy: 0.1)
        let shrunk = PathShape.offset([square], by: -10, join: .miter)
        XCTAssertEqual(shrunk.first?.cgPath.boundingBoxOfPath.width ?? 0, 80, accuracy: 0.1)
    }

    func testToggleCorner() {
        var shape = square
        shape.toggleCorner(0)
        XCTAssertFalse(shape.points[0].isCorner)
        shape.toggleCorner(0)
        XCTAssertEqual(shape, square)
    }

    func testAffineInverse() throws {
        let transform = Affine.translation(5, 6) * .rotation(degrees: 30) * .scale(2, 3)
        let back = try XCTUnwrap(transform.inverse).apply(transform.apply(Vec2(x: 7, y: -4)))
        XCTAssertEqual(back.x, 7, accuracy: 1e-9)
        XCTAssertEqual(back.y, -4, accuracy: 1e-9)
    }
}
