import XCTest
@testable import IosEffects

final class TrackingTests: XCTestCase {
    private let size = CGSize(width: 320, height: 240)

    private func analyze(_ url: URL, _ kind: MotionTrack.Kind, _ area: CGRect, start: Double = 0,
                         direction: MotionAnalyzer.Direction = .both) async throws -> MotionTrack {
        let footage = try await MediaImporter.describe(url)
        let request = MotionAnalyzer.Request(kind: kind, area: area, reach: 16, start: start,
                                             range: 0...footage.duration, direction: direction)
        return try await MotionAnalyzer(url: url, footage: footage).run(request) { _ in }
    }

    /// Turns and grows around the middle of the picture while drifting.
    private func swirl(_ index: Int) -> Affine {
        let t = Double(index)
        return .translation(160 + t * 1.5, 120 - t) * .rotation(degrees: t * 0.8)
            * .scale(1 + t * 0.006, 1 + t * 0.006) * .translation(-160, -120)
    }

    func testPointFollowsSubpixelMovement() async throws {
        let url = try await TestVideo.moving(frames: 20) { .translation(Double($0) * 2.3, sin(Double($0) * 0.5) * 6) }
        let track = try await analyze(url, .point, CGRect(x: 130, y: 100, width: 40, height: 40))
        XCTAssertEqual(track.frames.count, 20)
        for (index, frame) in track.frames.enumerated() {
            XCTAssertEqual(frame.x - track.origin.x, Double(index) * 2.3, accuracy: 0.4, "x in frame \(index)")
            XCTAssertEqual(frame.y - track.origin.y, sin(Double(index) * 0.5) * 6, accuracy: 0.4, "y in frame \(index)")
        }
    }

    func testRegionFollowsTurnAndSize() async throws {
        let url = try await TestVideo.moving(frames: 24, motion: swirl)
        let track = try await analyze(url, .region, CGRect(x: 90, y: 60, width: 140, height: 120))
        let last = try XCTUnwrap(track.frames.last)
        XCTAssertEqual(track.frames.count, 24)
        XCTAssertEqual(last.rotation, 23 * 0.8, accuracy: 0.4)
        XCTAssertEqual(last.scale, 1 + 23 * 0.006, accuracy: 0.01)
        let place = swirl(23).apply(track.origin)
        XCTAssertEqual(last.x, place.x, accuracy: 0.8)
        XCTAssertEqual(last.y, place.y, accuracy: 0.8)
    }

    func testTrackingBothWaysFromTheMiddle() async throws {
        let url = try await TestVideo.moving(frames: 30) { .translation(Double($0) * 1.5, 0) }
        let track = try await analyze(url, .point, CGRect(x: 140, y: 100, width: 40, height: 40), start: 0.5)
        XCTAssertEqual(track.frames.count, 30)
        XCTAssertEqual(track.frames.map(\.time), track.frames.map(\.time).sorted())
        XCTAssertEqual(track.frames[0].x - track.origin.x, -22.5, accuracy: 0.5)
        XCTAssertEqual(track.frames[29].x - track.origin.x, 21, accuracy: 0.5)
    }

    func testFlatAreasAreRefused() async throws {
        let url = try await TestVideo.write(frames: 3) { context, _ in
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
        }
        do {
            _ = try await analyze(url, .point, CGRect(x: 140, y: 100, width: 40, height: 40))
            XCTFail("Should have thrown")
        } catch {
            XCTAssertTrue(error is MotionAnalyzer.Failure)
        }
    }

    func testRobustFitIgnoresOutliers() throws {
        let motion = Affine.translation(5, -3) * .rotation(degrees: 10)
        var pairs = (0..<12).map { index -> (from: Vec2, to: Vec2) in
            let from = Vec2(x: Double(index % 4) * 40, y: Double(index / 4) * 40)
            return (from, motion.apply(from))
        }
        for index in [1, 5, 8, 10] { pairs[index].to = pairs[index].to + Vec2(x: 30, y: Double(index)) }
        let fit = try XCTUnwrap(RegionTracker.fit(pairs))
        XCTAssertEqual(fit.a, motion.a, accuracy: 1e-6)
        XCTAssertEqual(fit.x, motion.x, accuracy: 1e-6)
    }

    // MARK: Using tracks

    private func track(_ kind: MotionTrack.Kind, _ motion: (Double) -> Affine, origin: Vec2) -> MotionTrack {
        MotionTrack(name: "Track", kind: kind, origin: origin, frames: (0..<30).map {
            .init(time: Double($0) / 30, motion: motion(Double($0)), origin: origin)
        })
    }

    private func composition() -> (Composition, UUID, UUID) {
        let footage = FootageContent(fileName: "a.mov", kind: .video, width: 320, height: 240, duration: 1, frameRate: 30)
        var video = Layer(name: "Video", content: .footage(footage),
                          transform: LayerTransform(anchorPoint: Vec3(x: 160, y: 120), position: Vec3(x: 160, y: 120)),
                          inPoint: 0, outPoint: 1)
        video.transform.scale = AnimatableProperty(Vec3(x: 50, y: 50, z: 100))
        let sticker = Layer(name: "Sticker", content: .solid(color: .white, width: 20, height: 20),
                            transform: LayerTransform(anchorPoint: Vec3(x: 10, y: 10), position: Vec3(x: 200, y: 50)),
                            inPoint: 0, outPoint: 1)
        var composition = Composition(name: "Main", settings: CompositionSettings(width: 320, height: 240, duration: 1))
        composition.layers = [sticker, video]
        return (composition, video.id, sticker.id)
    }

    func testLayersFollowWithTheirOffset() throws {
        var (composition, video, sticker) = composition()
        let moving = track(.point, { .translation($0 * 4, $0 * -2) }, origin: Vec2(x: 100, y: 100))
        composition.follow(moving, on: video, with: sticker, now: 0, turns: false, grows: false)
        // The video is shown at half size, so the sticker moves half as far.
        let end = try XCTUnwrap(composition.layer(sticker)).transform.position.value(at: 10.0 / 30)
        XCTAssertEqual(end.x, 220, accuracy: 0.01)
        XCTAssertEqual(end.y, 40, accuracy: 0.01)
        composition.follow(moving, on: video, with: sticker, now: nil, turns: false, grows: false)
        let centered = try XCTUnwrap(composition.layer(sticker)).transform.position.value(at: 0)
        XCTAssertEqual(centered.x, 130, accuracy: 0.01)
        XCTAssertEqual(centered.y, 110, accuracy: 0.01)
    }

    func testRegionsPassOnTurnAndSize() throws {
        var (composition, video, sticker) = composition()
        let turning = track(.region, { .rotation(degrees: $0) * .scale(1 + $0 * 0.01, 1 + $0 * 0.01) }, origin: .zero)
        composition.follow(turning, on: video, with: sticker, now: 0, turns: true, grows: true)
        let transform = try XCTUnwrap(composition.layer(sticker)).transform
        XCTAssertEqual(transform.rotationZ.value(at: 20.0 / 30), 20, accuracy: 0.01)
        XCTAssertEqual(transform.scale.value(at: 20.0 / 30).x, 120, accuracy: 0.01)
    }

    func testMasksFollow() throws {
        var (composition, video, _) = composition()
        let mask = Mask(name: "Mask", path: .rectangle(CGRect(x: 90, y: 90, width: 20, height: 20)))
        composition.updateLayer(video) { $0.masks = [mask] }
        composition.follow(track(.point, { .translation($0 * 3, 0) }, origin: Vec2(x: 100, y: 100)), on: video,
                           mask: mask.id, now: 0)
        let path = try XCTUnwrap(composition.layer(video)).masks[0].pathProperty
        XCTAssertEqual(path.value(at: 20.0 / 30).points[0].position.x, 150, accuracy: 0.01)
    }

    func testStabilizerCancelsMotion() throws {
        let shaky = track(.camera, { .translation(sin($0) * 5, cos($0 * 1.7) * 4) * .rotation(degrees: sin($0 * 0.9)) },
                          origin: Vec2(x: 160, y: 120))
        let center = Vec2(x: 160, y: 120)
        for mode in Stabilizer.Mode.allCases {
            let steps = Stabilizer.steps(for: shaky, size: size, mode: mode)
            XCTAssertEqual(steps.count, 30)
            let zoom = try XCTUnwrap(steps.first).scale
            XCTAssertGreaterThan(zoom, 1)
            XCTAssertLessThan(zoom, 1.2)
            // Where one spot of the scene ends up, frame by frame.
            let spots = zip(steps, shaky.frames).map { step, frame -> Vec2 in
                let fix = Affine.translation(step.position.x, step.position.y) * .rotation(degrees: step.rotation)
                    * .scale(step.scale, step.scale) * .translation(-center.x, -center.y)
                return fix.apply(frame.motion(from: shaky.origin).apply(Vec2(x: 60, y: 60)))
            }
            let largest = zip(spots, spots.dropFirst()).map { ($1 - $0).length }.max() ?? 99
            XCTAssertLessThan(largest, mode == .locked ? 0.01 : 1, mode.title)
        }
    }

    func testStabilizerBecomesAnEffect() throws {
        var (composition, video, _) = composition()
        let shaky = track(.camera, { .translation(sin($0) * 5, 0) }, origin: Vec2(x: 160, y: 120))
        composition.updateLayer(video) {
            $0.tracks = [shaky]
            $0.applyStabilizer(shaky.id, mode: .smooth)
            $0.applyStabilizer(shaky.id, mode: .locked)
        }
        let layer = try XCTUnwrap(composition.layer(video))
        XCTAssertEqual(layer.effects.count, 1)
        XCTAssertEqual(layer.tracks[0].effectID, layer.effects[0].id)
    }
}
