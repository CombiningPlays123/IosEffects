import XCTest
@testable import IosEffects

@MainActor
final class EditingTests: XCTestCase {
    private func makeModel() throws -> (model: EditorModel, store: ProjectStore, url: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let store = ProjectStore(directory: directory)
        let url = try store.create(name: "Test", settings: CompositionSettings(width: 100, height: 200, duration: 2))
        return (EditorModel(project: try store.load(url), url: url, store: store), store, url)
    }

    private func addSolid(to model: EditorModel, _ name: String = "Solid") throws -> UUID {
        model.addLayer(.solid(color: .white, width: 10, height: 10), name: name, label: .red)
        return try XCTUnwrap(model.selectedLayerID)
    }

    func testUndoAndRedo() throws {
        let model = try makeModel().model
        _ = try addSolid(to: model)
        XCTAssertEqual(model.composition.layers.count, 1)
        model.undo()
        XCTAssertTrue(model.composition.layers.isEmpty)
        XCTAssertNil(model.selectedLayerID)
        model.redo()
        XCTAssertEqual(model.composition.layers.count, 1)
    }

    func testOneDragIsOneUndoStep() throws {
        let model = try makeModel().model
        let id = try addSolid(to: model)
        for _ in 0..<2 {
            for x in 1...5 {
                model.editLayer(id, "Move", mergeKey: "drag") {
                    $0.transform.position.setValue(Vec3(x: Double(x), y: 0), at: 0)
                }
            }
            model.endGesture()
            model.editLayer(id, "Move", mergeKey: "drag") { $0.transform.position.setValue(.zero, at: 0) }
            model.endGesture()
        }
        XCTAssertEqual(model.history.undoStack.count, 5)
    }

    func testEditsThatChangeNothingAreNotRecorded() throws {
        let model = try makeModel().model
        let id = try addSolid(to: model)
        let count = model.history.undoStack.count
        model.editLayer(id, "Nothing") { $0.isVisible = true }
        XCTAssertEqual(model.history.undoStack.count, count)
    }

    func testSplitDuplicateAndDelete() throws {
        let model = try makeModel().model
        let id = try addSolid(to: model)
        model.seek(to: 1)
        model.splitLayer(id)
        let layers = model.composition.layers
        XCTAssertEqual(layers.map(\.inPoint), [1, 0])
        XCTAssertEqual(layers.map(\.outPoint), [2, 1])

        model.editLayer(layers[0].id, "Parent") { $0.parentID = id }
        model.deleteLayer(id)
        XCTAssertNil(model.composition.layers[0].parentID)
    }

    func testSlidingALayerCarriesItsKeyframes() throws {
        let model = try makeModel().model
        let id = try addSolid(to: model)
        model.editLayer(id, "Animate") {
            $0.transform.opacity.insert(Keyframe(time: 0, value: 0))
            $0.transform.opacity.insert(Keyframe(time: 1, value: 100))
        }
        model.edit("Slide") { $0.slideLayer(id, by: 0.5) }
        let layer = try XCTUnwrap(model.composition.layer(id))
        XCTAssertEqual(layer.inPoint, 0.5)
        XCTAssertEqual(layer.transform.opacity.value(at: layer.layerTime(at: 1)), 50, accuracy: 1e-9)
    }

    func testParentingRefusesLoops() throws {
        let model = try makeModel().model
        let a = try addSolid(to: model, "A")
        let b = try addSolid(to: model, "B")
        model.editLayer(b, "Parent") { $0.parentID = a }
        XCTAssertFalse(model.composition.canParent(a, to: b))
        XCTAssertFalse(model.composition.canParent(a, to: a))
        XCTAssertTrue(model.composition.canParent(b, to: a))
    }

    func testSavingAndOlderFilesWithoutNewFields() throws {
        let (model, store, url) = try makeModel()
        _ = try addSolid(to: model)
        model.saveNow()
        XCTAssertEqual(try store.load(url).compositions, model.project.compositions)

        // Strip the optional fields, as if saved by an earlier version.
        let layer = try XCTUnwrap(model.composition.layers.first)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(layer)) as? [String: Any])
        for key in ["blendMode", "label", "hasMotionBlur", "cameraZoom", "isSolo", "isLocked", "startTime"] {
            json[key] = nil
        }
        let old = try JSONDecoder().decode(Layer.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.blendMode, .normal)
        XCTAssertEqual(old.id, layer.id)
    }

    func testSeekingStaysOnFramesInsideTheComposition() throws {
        let model = try makeModel().model
        model.seek(to: 99)
        XCTAssertEqual(model.currentFrame, 59)
        model.step(by: 1)
        XCTAssertEqual(model.currentFrame, 59)
        model.seek(to: 0.51)
        XCTAssertEqual(model.currentFrame, 15)
    }

    func testTimelineScale() {
        var scale = TimelineScale(duration: 10, frameRate: 30, width: 328)
        XCTAssertEqual(scale.x(at: 0), 14)
        XCTAssertEqual(scale.x(at: 10), 314, accuracy: 1e-9)
        let time = scale.time(at: 200)
        scale.zoom(by: 4, around: 200)
        XCTAssertEqual(scale.time(at: 200), time, accuracy: 1e-9)
        scale.scroll(to: 1e9)
        XCTAssertEqual(scale.x(at: 10), 314, accuracy: 1e-9)
    }
}
