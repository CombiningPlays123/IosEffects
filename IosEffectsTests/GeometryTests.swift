import XCTest
@testable import IosEffects

final class GeometryTests: XCTestCase {
    private let settings = CompositionSettings(width: 1000, height: 500)

    private func layer(at position: Vec3, anchor: Vec3 = .zero) -> Layer {
        Layer(name: "Layer", content: .null, transform: LayerTransform(anchorPoint: anchor, position: position),
              inPoint: 0, outPoint: 10)
    }

    private func geometry(_ layers: Layer...) -> LayerGeometry {
        LayerGeometry(composition: Composition(name: "Comp", settings: settings, layers: layers), time: 0)
    }

    private func assertMaps(_ layer: Layer, in geometry: LayerGeometry, _ point: SIMD2<Double>,
                            to expected: SIMD2<Double>, line: UInt = #line) throws {
        let result = try XCTUnwrap(PlaneProjection(geometry.screenMatrix(for: layer)).toComposition(point), line: line)
        XCTAssertEqual(result.x, expected.x, accuracy: 1e-6, line: line)
        XCTAssertEqual(result.y, expected.y, accuracy: 1e-6, line: line)
    }

    func testScaleAndRotationHappenAroundTheAnchor() throws {
        var a = layer(at: Vec3(x: 100, y: 200), anchor: Vec3(x: 10, y: 10))
        a.transform.scale.setValue(Vec3(x: 200, y: 200, z: 100), at: 0)
        a.transform.rotationZ.setValue(90, at: 0)
        let g = geometry(a)
        try assertMaps(a, in: g, SIMD2(10, 10), to: SIMD2(100, 200))
        // y points down, so a positive quarter turn is clockwise: right becomes down.
        try assertMaps(a, in: g, SIMD2(20, 10), to: SIMD2(100, 220))
    }

    func testChildFollowsParent() throws {
        var parent = layer(at: Vec3(x: 100, y: 0))
        parent.transform.scale.setValue(Vec3(x: 50, y: 50, z: 100), at: 0)
        var child = layer(at: Vec3(x: 40, y: 20))
        child.parentID = parent.id
        try assertMaps(child, in: geometry(child, parent), SIMD2(0, 0), to: SIMD2(120, 10))
    }

    func testParentLoopsDontHang() throws {
        var a = layer(at: .zero)
        var b = layer(at: .zero)
        a.parentID = b.id
        b.parentID = a.id
        try assertMaps(a, in: geometry(a, b), SIMD2(5, 5), to: SIMD2(5, 5))
    }

    func test3DLayerAtZeroDepthMatches2D() throws {
        var a = layer(at: Vec3(x: 300, y: 100))
        a.transform.is3D = true
        try assertMaps(a, in: geometry(a), SIMD2(50, 60), to: SIMD2(350, 160))
    }

    func testDistantLayersShrinkTowardTheCenter() throws {
        let zoom = LayerGeometry.defaultZoom(width: 1000)
        var a = layer(at: Vec3(x: 700, y: 250, z: zoom))
        a.transform.is3D = true
        try assertMaps(a, in: geometry(a), SIMD2(0, 0), to: SIMD2(600, 250))
    }

    func testCameraLayerMatchesDefaultCameraThenMovesTheView() throws {
        let zoom = LayerGeometry.defaultZoom(width: 1000)
        var camera = layer(at: Vec3(x: 500, y: 250, z: -zoom), anchor: Vec3(x: 500, y: 250))
        camera.content = .camera
        camera.cameraZoom = AnimatableProperty(zoom)
        var a = layer(at: Vec3(x: 300, y: 100))
        a.transform.is3D = true
        try assertMaps(a, in: geometry(camera, a), SIMD2(0, 0), to: SIMD2(300, 100))

        camera.transform.position.setValue(Vec3(x: 600, y: 250, z: -zoom), at: 0)
        camera.transform.anchorPoint.setValue(Vec3(x: 600, y: 250), at: 0)
        try assertMaps(a, in: geometry(camera, a), SIMD2(0, 0), to: SIMD2(200, 100))
    }

    func testPlaneProjectionRoundTripsThroughPerspective() throws {
        var a = layer(at: Vec3(x: 480, y: 260, z: 80), anchor: Vec3(x: 50, y: 50))
        a.transform.is3D = true
        a.transform.rotationY.setValue(50, at: 0)
        a.transform.rotationX.setValue(20, at: 0)
        let plane = PlaneProjection(geometry(a).screenMatrix(for: a))
        let point = try XCTUnwrap(plane.toPlane(XCTUnwrap(plane.toComposition(SIMD2(12, 34)))))
        XCTAssertEqual(point.x, 12, accuracy: 1e-6)
        XCTAssertEqual(point.y, 34, accuracy: 1e-6)
    }

    func testDraggingAParentedLayerFollowsTheFinger() throws {
        var parent = layer(at: Vec3(x: 100, y: 0))
        parent.transform.scale.setValue(Vec3(x: 50, y: 50, z: 100), at: 0)
        var child = layer(at: .zero)
        child.parentID = parent.id
        var drag = LayerDrag(handle: .body, layer: child, geometry: geometry(child, parent), start: SIMD2(100, 0))
        drag.apply(at: SIMD2(110, 20), to: &child)
        XCTAssertEqual(child.transform.position.baseValue, Vec3(x: 20, y: 40))
    }

    func testCornerAndEdgeDragsScale() {
        var a = layer(at: Vec3(x: 100, y: 100))
        let g = geometry(a)
        var corner = LayerDrag(handle: .scale(x: 1, y: 1), layer: a, geometry: g, start: SIMD2(150, 150))
        corner.apply(at: SIMD2(200, 200), to: &a)
        XCTAssertEqual(a.transform.scale.baseValue, Vec3(x: 200, y: 200, z: 100))
        var edge = LayerDrag(handle: .scale(x: 1, y: 0), layer: a, geometry: geometry(a), start: SIMD2(200, 100))
        edge.apply(at: SIMD2(150, 100), to: &a)
        XCTAssertEqual(a.transform.scale.baseValue, Vec3(x: 100, y: 200, z: 100))
    }

    func testRotationKeepsCountingPastAHalfTurn() {
        var a = layer(at: Vec3(x: 100, y: 100))
        var drag = LayerDrag(handle: .rotate, layer: a, geometry: geometry(a), start: SIMD2(200, 100))
        for degrees in stride(from: 0.0, through: 270, by: 30) {
            let angle = degrees * .pi / 180
            drag.apply(at: SIMD2(100 + 100 * cos(angle), 100 + 100 * sin(angle)), to: &a)
        }
        XCTAssertEqual(a.transform.rotationZ.baseValue, 270, accuracy: 0.01)
    }

    func testViewerZoomKeepsThePointUnderTheFingers() {
        var transform = ViewerTransform(viewSize: CGSize(width: 390, height: 400),
                                        compositionSize: CGSize(width: 1080, height: 1920))
        let center = CGPoint(x: 120, y: 90)
        let before = transform.toComposition(center)
        transform.zoom(by: 3, around: center)
        let after = transform.toComposition(center)
        XCTAssertEqual(before.x, after.x, accuracy: 1e-6)
        XCTAssertEqual(before.y, after.y, accuracy: 1e-6)
    }
}
