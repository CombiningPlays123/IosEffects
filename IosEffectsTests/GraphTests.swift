import XCTest
@testable import IosEffects

final class GraphTests: XCTestCase {
    private func property(_ values: (Double, Double)...) -> AnimatableProperty<Double> {
        var property = AnimatableProperty(0.0)
        for (time, value) in values { property.insert(Keyframe(time: time, value: value)) }
        return property
    }

    func testSpeeds() {
        var p = property((0, 0), (2, 100))
        XCTAssertEqual(p.speeds(inSegment: 0, at: 1)[0], 50, accuracy: 1e-6)
        p.applyEasyEase(incoming: true, outgoing: true, to: Set(p.keyframes.map(\.id)))
        XCTAssertEqual(p.speeds(inSegment: 0, at: 0)[0], 0, accuracy: 0.01)
        XCTAssertEqual(p.speeds(inSegment: 0, at: 1)[0], 75, accuracy: 0.01)
        XCTAssertEqual(p.speeds(inSegment: 5, at: 1), [0])
    }

    func testAutoBezierFollowsItsNeighbors() {
        var p = property((0, 0), (1, 10), (2, 100))
        p.applyStyle(.autoBezier, to: [p.keyframes[1].id])
        XCTAssertEqual(p.keyframes[1].timing.ease(.outgoing, component: 0).speed, 50)
        p.setKeyframeComponents([200], of: p.keyframes[2].id)
        XCTAssertEqual(p.keyframes[1].timing.ease(.incoming, component: 0).speed, 100)
    }

    func testContinuousKeyframesShareSpeedAndBezierOnesDont() {
        var p = property((0, 0), (1, 10), (2, 20))
        let id = p.keyframes[1].id
        let ease = TemporalEase(speed: 33, influence: 0.8)
        p.applyStyle(.continuousBezier, to: [id])
        p.setHandle(ease, side: .outgoing, component: 0, of: id)
        XCTAssertEqual(p.keyframes[1].timing.ease(.incoming, component: 0).speed, 33)
        XCTAssertNotEqual(p.keyframes[1].timing.ease(.incoming, component: 0).influence, 0.8)

        p.applyStyle(.bezier, to: [id])
        p.setHandle(TemporalEase(speed: -5, influence: 0.2), side: .outgoing, component: 0, of: id)
        XCTAssertEqual(p.keyframes[1].timing.ease(.incoming, component: 0).speed, 33)
    }

    func testHandlesAreIndependentPerComponent() {
        var p = AnimatableProperty(Vec3.zero)
        p.insert(Keyframe(time: 0, value: .zero))
        p.insert(Keyframe(time: 1, value: Vec3(x: 10, y: 10, z: 10)))
        let id = p.keyframes[0].id
        p.applyEasyEase(incoming: true, outgoing: true, to: [id])
        p.setHandle(TemporalEase(speed: 40, influence: 0.5), side: .outgoing, component: 1, of: id)
        XCTAssertEqual(p.keyframes[0].easeOut.map(\.speed), [0, 40, 0])
    }

    func testDraggingAHandleToWhereItIsChangesNothing() throws {
        for mode in GraphMode.allCases {
            var p = property((0, 0), (2, 100), (3, 40))
            let id = p.keyframes[1].id
            p.applyStyle(.bezier, to: [id])
            let content = GraphContent(p, componentCount: 1, mode: mode, selected: [id])
            XCTAssertEqual(content.handles.count, 2)
            for handle in content.handles {
                let before = p.keyframes[1].timing.ease(handle.side, component: 0)
                let after = GraphContent.ease(for: handle, draggedTo: handle.time, value: handle.value, mode: mode)
                XCTAssertEqual(after.speed, before.speed, accuracy: 1e-9)
                XCTAssertEqual(after.influence, before.influence, accuracy: 1e-9)
            }
        }
    }

    func testHandleInfluenceStaysWithinTheSegment() throws {
        var p = property((0, 0), (2, 100))
        let id = p.keyframes[0].id
        p.applyEasyEase(incoming: true, outgoing: true, to: [id])
        let handle = try XCTUnwrap(GraphContent(p, componentCount: 1, mode: .value, selected: [id]).handles.first)
        XCTAssertEqual(GraphContent.ease(for: handle, draggedTo: 99, value: 0, mode: .value).influence, 1)
        XCTAssertEqual(GraphContent.ease(for: handle, draggedTo: -5, value: 0, mode: .value).influence, 0.001,
                       accuracy: 1e-9)
    }

    func testGraphCurvesAndAxis() {
        let p = property((0, 10), (1, 30))
        let content = GraphContent(p, componentCount: 1, mode: .value, selected: [])
        XCTAssertEqual(content.curves[0].points.first?.value, 10)
        XCTAssertEqual(content.curves[0].points.last?.value, 30)
        XCTAssertEqual(content.valueRange, 10...30)

        let axis = GraphAxis(range: 10...30, height: 200)
        XCTAssertLessThan(axis.y(of: 30), axis.y(of: 10))
        XCTAssertEqual(axis.value(at: axis.y(of: 17)), 17, accuracy: 1e-9)
        XCTAssertEqual(axis.gridValues, [10, 15, 20, 25, 30])
        // A flat animation still gets a usable range.
        let flat = GraphContent(property((0, 5), (1, 5)), componentCount: 1, mode: .value, selected: []).valueRange
        XCTAssertLessThan(flat.lowerBound, 5)
        XCTAssertGreaterThan(flat.upperBound, 5)
    }

    func testOverlappingScaleCurvesCountAsOne() {
        var p = AnimatableProperty(Vec3.zero)
        p.insert(Keyframe(time: 0, value: Vec3(x: 80, y: 80, z: 100)))
        XCTAssertEqual(p.summaries[0].components(matching: 0, of: 3), [0, 1])
        p.setKeyframeComponents([80, 70, 100], of: p.keyframes[0].id)
        XCTAssertEqual(p.summaries[0].components(matching: 0, of: 3), [0])
    }

    func testProportionalScale() throws {
        var layer = Layer(name: "A", content: .null, transform: LayerTransform(anchorPoint: .zero, position: .zero),
                          inPoint: 0, outPoint: 1)
        let scale = try XCTUnwrap(layer.property("scale"))
        scale.setValue(50, component: 1, in: &layer, at: 0)
        scale.setValue(200, component: 0, in: &layer, at: 0, proportional: true)
        XCTAssertEqual(layer.transform.scale.baseValue, Vec3(x: 200, y: 100, z: 200))
        scale.setValue(0, component: 0, in: &layer, at: 0, proportional: true)
        scale.setValue(30, component: 0, in: &layer, at: 0, proportional: true)
        XCTAssertEqual(layer.transform.scale.baseValue, Vec3(x: 30, y: 30, z: 30))
    }

    func testCurvedPathTangents() throws {
        var p = AnimatableProperty(Vec3.zero, isSpatial: true)
        for (time, x, y) in [(0.0, 0.0, 0.0), (1.0, 60.0, 90.0), (2.0, 120.0, 0.0)] {
            p.insert(Keyframe(time: time, value: Vec3(x: x, y: y)))
        }
        let ids = Set(p.keyframes.map(\.id))
        p.setPathCurved(true, for: ids)
        XCTAssertEqual(p.keyframes[1].tangentOut, Vec3(x: 20, y: 0))
        XCTAssertEqual(p.keyframes[1].tangentIn, Vec3(x: -20, y: 0))
        p.setPathCurved(false, for: ids)
        XCTAssertNil(p.keyframes[1].tangentOut)
    }

    func testMotionPathDrags() throws {
        var layer = Layer(name: "A", content: .null, transform: LayerTransform(anchorPoint: .zero, position: .zero),
                          inPoint: 0, outPoint: 9)
        for (time, x) in [(0.0, 10.0), (1.0, 50.0), (2.0, 90.0)] {
            layer.transform.position.insert(Keyframe(time: time, value: Vec3(x: x, y: 50)))
        }
        let ids = layer.transform.position.keyframes.map(\.id)
        layer.transform.position.setPathCurved(true, for: Set(ids))
        let geometry = LayerGeometry(composition: Composition(
            name: "C", settings: CompositionSettings(width: 100, height: 100), layers: [layer]), time: 1)
        let transform = ViewerTransform(viewSize: CGSize(width: 1024, height: 1024),
                                        compositionSize: CGSize(width: 100, height: 100))
        let path = try XCTUnwrap(MotionPath(layer: layer, geometry: geometry, transform: transform, selected: []))
        XCTAssertEqual(path.nodes.count, 3)
        XCTAssertEqual(path.tangents.count, 2)
        XCTAssertEqual(path.dots.count, 61)
        XCTAssertEqual(path.grab(at: transform.toView(SIMD2(10, 50))), .node(ids[0]))

        let node = try XCTUnwrap(MotionPathDrag(grab: .node(ids[1]), layer: layer, geometry: geometry, start: SIMD2(50, 50)))
        node.apply(at: SIMD2(55, 70), to: &layer)
        XCTAssertEqual(layer.transform.position.keyframes[1].value, Vec3(x: 55, y: 70))

        let start = try XCTUnwrap(layer.transform.position.keyframes[1].tangentOut)
        let tangent = try XCTUnwrap(MotionPathDrag(grab: .tangent(ids[1], .outgoing), layer: layer, geometry: geometry,
                                                   start: SIMD2(55 + start.x, 70)))
        tangent.apply(at: SIMD2(55, 70 + start.x.rounded()), to: &layer)
        let incoming = try XCTUnwrap(layer.transform.position.keyframes[1].tangentIn)
        XCTAssertLessThan(incoming.y, -10)
        XCTAssertEqual(incoming.x, 0, accuracy: 0.6)
    }
}
