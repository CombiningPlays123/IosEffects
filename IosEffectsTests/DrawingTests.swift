import XCTest
@testable import IosEffects

/// Drives the editor the way fingers on the viewer do.
@MainActor
final class DrawingTests: XCTestCase {
    private var model: EditorModel!
    /// One view point per composition pixel would make touches too coarse, so this shows the frame at half size.
    private let transform = ViewerTransform(viewSize: CGSize(width: 224, height: 224),
                                            compositionSize: CGSize(width: 400, height: 400))

    override func setUp() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = ProjectStore(directory: folder)
        let url = try store.create(name: "Test", settings: CompositionSettings(width: 400, height: 400, duration: 2))
        model = EditorModel(project: try store.load(url), url: url, store: store)
    }

    private func view(_ x: Double, _ y: Double) -> CGPoint { transform.toView(SIMD2(x, y)) }

    private func drag(_ touch: inout PathTouch, from a: (Double, Double), to b: (Double, Double)) {
        let start = view(a.0, a.1), end = view(b.0, b.1)
        for (phase, part) in [(PanGesture.Phase.began, 0.1), (.changed, 0.6), (.ended, 1)] {
            touch.pan(PanGesture(phase: phase, start: start,
                                 translation: CGSize(width: (end.x - start.x) * part, height: (end.y - start.y) * part)),
                      model, transform)
        }
    }

    private func addSolid() -> UUID {
        model.addLayer(.solid(color: .white, width: 200, height: 200), name: "Solid", label: .red)
        return model.selectedLayerID!
    }

    func testPenDrawsAMask() throws {
        let id = addSolid()
        var touch = PathTouch()
        model.startDrawing(.pen, .mask(layerID: id))
        // The solid covers 100 to 300, so its own pixels start at 100.
        touch.tap(at: view(120, 120), model, transform)
        touch.tap(at: view(280, 120), model, transform)
        drag(&touch, from: (200, 280), to: (160, 280))
        XCTAssertEqual(model.selectedLayer?.masks.first?.isActive, false)
        touch.tap(at: view(120, 120), model, transform)
        let path = try XCTUnwrap(model.selectedLayer?.masks.first).pathProperty.baseValue
        XCTAssertTrue(path.isClosed)
        XCTAssertEqual(path.points.count, 3)
        XCTAssertEqual(path.points[0].position.x, 20, accuracy: 0.01)
        XCTAssertEqual(path.points[2].position.y, 180, accuracy: 0.01)
        XCTAssertEqual(path.points[2].tangentOut.x, -40, accuracy: 0.01)
        XCTAssertEqual(path.points[2].tangentIn.x, 40, accuracy: 0.01)
        XCTAssertNil(model.drawing)
        XCTAssertNotNil(model.activePath, "Its points should be ready to adjust")
    }

    func testPenLayerShrinksToItsDrawingWithoutMoving() throws {
        var touch = PathTouch()
        model.startDrawing(.pen, .newShape)
        for place in [(100.0, 50.0), (300.0, 50.0), (300.0, 150.0)] { touch.tap(at: view(place.0, place.1), model, transform) }
        touch.tap(at: view(100, 50), model, transform)
        let active = try XCTUnwrap(model.activePath)
        XCTAssertEqual(model.project.size(of: active.layer, in: model.composition), CGSize(width: 200, height: 100))
        let first = try XCTUnwrap(active.space.toComposition(active.shape.points[0].position))
        XCTAssertEqual(first.x, 100, accuracy: 0.01)
        XCTAssertEqual(first.y, 50, accuracy: 0.01)
    }

    func testDraggingOutShapes() throws {
        var touch = PathTouch()
        model.startDrawing(.rectangle, .newShape)
        drag(&touch, from: (50, 60), to: (150, 120))
        XCTAssertNil(model.drawing)
        XCTAssertEqual(model.composition.layers.count, 1)
        let layer = try XCTUnwrap(model.selectedLayer)
        XCTAssertEqual(layer.transform.position.baseValue, Vec3(x: 100, y: 90))
        XCTAssertEqual(layer.content.intrinsicSize, CGSize(width: 100, height: 60))
        model.undo()
        XCTAssertEqual(model.composition.layers.count, 0, "One drag is one undo step")
    }

    func testDraggingOutAMaskAndASecondShape() throws {
        let id = addSolid()
        var touch = PathTouch()
        model.startDrawing(.ellipse, .mask(layerID: id))
        drag(&touch, from: (120, 120), to: (220, 200))
        let box = try XCTUnwrap(model.selectedLayer?.masks.first).pathProperty.baseValue.cgPath.boundingBoxOfPath
        XCTAssertEqual(box.minX, 20, accuracy: 0.1)
        XCTAssertEqual(box.width, 100, accuracy: 0.1)
        XCTAssertEqual(model.selectedLayer?.masks.count, 1)

        model.endPathEditing()
        model.startDrawing(.star, .newShape)
        drag(&touch, from: (100, 100), to: (200, 200))
        let shape = try XCTUnwrap(model.selectedLayerID)
        model.startDrawing(.ellipse, .shape(layerID: shape))
        drag(&touch, from: (200, 200), to: (300, 300))
        let groups = try XCTUnwrap(model.selectedLayer?.shapes)
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(model.selectedLayer?[point: EffectParameterKey(ownerID: groups[0].id, parameterID: "position")].baseValue,
                       Vec3(x: 100, y: 100))
    }

    func testMovingAddingAndDeletingPoints() throws {
        let id = addSolid()
        model.addMask(.rectangle(CGRect(x: 50, y: 50, width: 100, height: 100)), to: id)
        let mask = try XCTUnwrap(model.selectedLayer?.masks.first)
        model.editPath(PathReference(layerID: id, ownerID: mask.id))
        func points() -> [PathPoint] { model.activePath?.shape.points ?? [] }
        var touch = PathTouch()
        drag(&touch, from: (150, 150), to: (130, 140))
        XCTAssertEqual(points()[0].position.x, 30, accuracy: 0.01)
        XCTAssertEqual(points()[0].position.y, 40, accuracy: 0.01)
        touch.tap(at: view(250, 200), model, transform)
        XCTAssertEqual(points().count, 5)
        XCTAssertEqual(model.selectedPathPoint, 2)
        model.togglePathCorner()
        XCTAssertFalse(points()[2].isCorner)
        model.deletePathPoint()
        XCTAssertEqual(points().count, 4)
        // Inside the outline: everything moves.
        let before = points()[2].position
        drag(&touch, from: (200, 200), to: (210, 200))
        XCTAssertEqual(points()[2].position.x, before.x + 10, accuracy: 0.01)
    }

    func testSmoothPointsStaySmooth() {
        let shape = PathShape(points: [PathPoint(Vec2(x: 0, y: 0), tangentIn: Vec2(x: -10, y: 0), tangentOut: Vec2(x: 20, y: 0)),
                                       PathPoint(50, 50)])
        let moved = PathTouch.move(.tangent(0, .outgoing), of: shape, by: Vec2(x: -20, y: 20))
        XCTAssertEqual(moved.points[0].tangentOut, Vec2(x: 0, y: 20))
        XCTAssertEqual(moved.points[0].tangentIn.y, -10, accuracy: 1e-9)
    }

    func testImportTrackAndStabilize() async throws {
        let url = try await TestVideo.moving(frames: 20) { .translation(Double($0) * 2, 0) }
        try await model.importMedia(url)
        let video = try XCTUnwrap(model.selectedLayer)
        XCTAssertEqual(video.transform.scale.baseValue.x, 125, accuracy: 0.01)
        model.startTracking(.region, on: video)
        XCTAssertNotNil(model.trackingSession)
        model.track(.both)
        try await finishTracking()
        let track = try XCTUnwrap(model.selectedLayer?.tracks.first)
        XCTAssertEqual(track.frames.count, 20)

        model.applyTrack(track.id, of: video.id, to: .newNull, turns: true, grows: true)
        let null = try XCTUnwrap(model.selectedLayer)
        XCTAssertEqual(null.content, .null)
        let start = null.transform.position.value(at: 0), end = null.transform.position.value(at: 19.0 / 30)
        // The video is enlarged by a quarter.
        XCTAssertEqual(end.x - start.x, 38 * 1.25, accuracy: 1.5)

        model.stabilize(try XCTUnwrap(model.composition.layer(video.id)), mode: .smooth)
        try await finishTracking()
        XCTAssertEqual(model.composition.layer(video.id)?.effects.map(\.type), ["transform"])
        model.undo()
        XCTAssertEqual(model.composition.layer(video.id)?.effects.count, 0)
    }

    private func finishTracking() async throws {
        for _ in 0..<600 where model.trackingTask != nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNil(model.trackingTask, "Tracking took too long")
        XCTAssertNil(model.trackingError)
    }
}
