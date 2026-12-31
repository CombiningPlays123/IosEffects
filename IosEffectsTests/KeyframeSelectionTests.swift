import XCTest
@testable import IosEffects

@MainActor
final class KeyframeSelectionTests: XCTestCase {
    private var model: EditorModel!
    private var layerID: UUID!

    override func setUp() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let project = Project(name: "Test", settings: CompositionSettings(width: 100, height: 100, duration: 10))
        model = EditorModel(project: project, url: directory.appending(path: "Test.iefx"),
                            store: ProjectStore(directory: directory))
        model.addLayer(.solid(color: .white, width: 10, height: 10), name: "Solid", label: .red)
        layerID = try XCTUnwrap(model.selectedLayerID)
        model.editLayer(layerID, "Animate") {
            for (time, value) in [(0.0, 0.0), (1.0, 50.0), (2.0, 100.0)] {
                $0.transform.opacity.insert(Keyframe(time: time, value: value))
            }
            $0.transform.position.insert(Keyframe(time: 1, value: Vec3(x: 5, y: 5)))
        }
    }

    private var opacity: AnimatableProperty<Double> { model.selectedLayer!.transform.opacity }

    private func select(_ indices: Int...) {
        model.selectedKeyframes = Set(indices.map {
            KeyframeReference(layerID: layerID, propertyID: "opacity", keyframeID: opacity.keyframes[$0].id)
        })
    }

    func testTappingReplacesOrExtendsTheSelection() {
        let references = opacity.keyframes.map {
            KeyframeReference(layerID: layerID, propertyID: "opacity", keyframeID: $0.id)
        }
        model.select(references[0])
        model.select(references[1])
        XCTAssertEqual(model.selectedKeyframes, [references[1]])
        model.isMultiSelecting = true
        model.select(references[2])
        XCTAssertEqual(model.selectedKeyframes.count, 2)
        model.select(references[2])
        XCTAssertEqual(model.selectedKeyframes, [references[1]])
    }

    func testDraggingPastAKeyframeDoesntEraseIt() {
        select(0)
        let original = model.composition
        model.moveSelectedKeyframes(from: original, by: 1)
        XCTAssertEqual(opacity.keyframes.map(\.value), [0, 100])
        model.moveSelectedKeyframes(from: original, by: 1.5)
        XCTAssertEqual(opacity.keyframes.map(\.value), [50, 0, 100])
        XCTAssertEqual(opacity.keyframes.map(\.time), [1, 1.5, 2])
        model.endGesture()
        model.undo()
        XCTAssertEqual(opacity.keyframes.map(\.time), [0, 1, 2])
    }

    func testCopyAndPasteKeepsSpacingAndEasing() {
        select(1, 2)
        model.applyEasyEase()
        model.copySelectedKeyframes()
        model.seek(to: 5)
        XCTAssertTrue(model.canPasteKeyframes)
        model.pasteKeyframes()
        XCTAssertEqual(opacity.keyframes.map(\.time), [0, 1, 2, 5, 6])
        XCTAssertEqual(opacity.keyframes.last?.interpolationIn, .bezier)
        XCTAssertEqual(model.selectedKeyframes.count, 2)
        XCTAssertEqual(Set(opacity.keyframes.map(\.id)).count, 5)
    }

    func testDeletingAcrossPropertiesClearsTheSelection() throws {
        let layer = try XCTUnwrap(model.selectedLayer)
        model.isMultiSelecting = true
        for id in ["opacity", "position"] { model.selectAllKeyframes(of: try XCTUnwrap(layer.property(id)), in: layer) }
        XCTAssertEqual(model.selectedKeyframes.count, 4)
        model.deleteSelectedKeyframes()
        XCTAssertFalse(opacity.isAnimated)
        XCTAssertTrue(model.selectedKeyframes.isEmpty)
        model.undo()
        XCTAssertEqual(opacity.keyframes.count, 3)
    }

    func testLockedLayersKeepTheirKeyframes() {
        select(0)
        model.editLayer(layerID, "Lock") { $0.isLocked = true }
        model.deleteSelectedKeyframes()
        XCTAssertEqual(opacity.keyframes.count, 3)
    }

    func testExpressionsAreTestedAndUndoable() throws {
        let target = PropertyReference(layerID: layerID, propertyID: "opacity")
        XCTAssertEqual(try model.test(PropertyExpression(source: "value + 5"), on: target).get(), [5])
        XCTAssertThrowsError(try model.test(PropertyExpression(source: "oops"), on: target).get())
        model.setExpression(PropertyExpression(source: "50"), for: target)
        XCTAssertNotNil(opacity.expression)
        let reopened = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(model.project))
        XCTAssertEqual(reopened.compositions, model.project.compositions)
        model.undo()
        XCTAssertNil(opacity.expression)
    }

    func testProjectsFromBeforeExpressionsStillOpen() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(opacity)) as? [String: Any])
        json["expression"] = nil
        json["keyframes"] = (json["keyframes"] as? [[String: Any]])?.map { keyframe in
            var keyframe = keyframe
            keyframe["smoothing"] = nil
            return keyframe
        }
        let data = try JSONSerialization.data(withJSONObject: json)
        XCTAssertEqual(try JSONDecoder().decode(AnimatableProperty<Double>.self, from: data), opacity)
    }
}
