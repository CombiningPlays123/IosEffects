import Metal
import XCTest
@testable import IosEffects

@MainActor
final class FootageTests: XCTestCase {
    private var renderer: Renderer!
    private var folder: URL!

    override func setUp() async throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("This simulator has no GPU") }
        renderer = try XCTUnwrap(Renderer(), "The shaders failed to load")
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        renderer.footage.directory = MediaImporter.directory(in: folder)
    }

    /// Ten frames, each a brighter gray than the last, with a red left half.
    private func steps(transform: CGAffineTransform = .identity) async throws -> FootageContent {
        let url = try await TestVideo.write(frames: 10, transform: transform) { context, index in
            // Not `CGColor(gray:)`, which has a gamma of its own.
            let gray = Double(index) * 0.1
            context.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 240))
        }
        return try await MediaImporter.add(url, to: folder)
    }

    private func layer(_ footage: FootageContent) -> Layer {
        let center = Vec3(x: Double(footage.width) / 2, y: Double(footage.height) / 2)
        return Layer(name: "Video", content: .footage(footage), transform: LayerTransform(anchorPoint: center, position: center),
                     inPoint: 0, outPoint: 2)
    }

    private func pixel(_ layer: Layer, _ x: Int, _ y: Int, time: Double, scale: Double = 1) async throws -> [Int] {
        let footage = try XCTUnwrap(layer.footage)
        var project = Project(name: "Test", settings: CompositionSettings(width: footage.width, height: footage.height, duration: 2))
        project.compositions[0].layers = [layer]
        let buffer = try XCTUnwrap(renderer.queue.makeCommandBuffer())
        let texture = try XCTUnwrap(renderer.renderFrame(of: project.mainCompositionID, in: project, at: time, scale: scale,
                                                         showsBackground: true, using: buffer))
        buffer.commit()
        await buffer.completed()
        XCTAssertNil(buffer.error)
        let pixels = Gallery.pixels(texture), start = (y * texture.width + x) * 4
        return [Int(pixels[start + 2]), Int(pixels[start + 1]), Int(pixels[start])]
    }

    func testImportDescribesAVideo() async throws {
        let footage = try await steps()
        XCTAssertEqual(footage.kind, .video)
        XCTAssertEqual([footage.width, footage.height], [320, 240])
        XCTAssertEqual(footage.duration, 1.0 / 3, accuracy: 0.02)
        XCTAssertEqual(footage.frameRate, 30, accuracy: 0.5)
    }

    func testFramesInAnyOrder() async throws {
        let layer = layer(try await steps())
        for index in [0, 1, 2, 5, 9, 4, 3, 2, 8, 0] {
            let color = try await pixel(layer, 220, 120, time: (Double(index) + 0.5) / 30)
            XCTAssertEqual(Double(color[1]), Double(index) * 25.5, accuracy: 9, "frame \(index)")
        }
        // The last frame stays when the layer is longer than its video.
        let last = try await pixel(layer, 220, 120, time: 1.5)
        XCTAssertEqual(Double(last[1]), 229.5, accuracy: 9)
    }

    func testColorsSurvive() async throws {
        let color = try await pixel(layer(try await steps()), 40, 120, time: 0.1)
        XCTAssertGreaterThan(color[0], 235)
        XCTAssertLessThan(color[1], 25)
        XCTAssertLessThan(color[2], 25)
    }

    func testPortraitVideoIsTurnedUpright() async throws {
        // How an iPhone held upright marks its videos: the picture needs a quarter turn clockwise.
        let footage = try await steps(transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 240, ty: 0))
        XCTAssertEqual([footage.width, footage.height], [240, 320])
        // Left becomes top.
        let top = try await pixel(layer(footage), 120, 30, time: 0), bottom = try await pixel(layer(footage), 120, 250, time: 0)
        XCTAssertGreaterThan(top[0], 200)
        XCTAssertLessThan(bottom[0], 40)
    }

    func testTimeRemapPicksSourceFrames() async throws {
        var layer = layer(try await steps())
        layer.timeRemap = AnimatableProperty(0.5 / 30 + 6.0 / 30)
        let color = try await pixel(layer, 220, 120, time: 0)
        XCTAssertEqual(Double(color[1]), 153, accuracy: 9)
    }

    func testPicturesAndNameClashes() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        try XCTUnwrap(TestVideo.pattern(side: 64).pngData()).write(to: url)
        let first = try await MediaImporter.add(url, to: folder), second = try await MediaImporter.add(url, to: folder)
        XCTAssertEqual(first.kind, .image)
        XCTAssertEqual(first.width, 64)
        XCTAssertNotEqual(first.fileName, second.fileName)
        _ = try await pixel(layer(first), 32, 32, time: 0)
    }

    func testUnreadableFilesLeaveNothingBehind() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        try Data("not a video".utf8).write(to: url)
        do {
            _ = try await MediaImporter.add(url, to: folder)
            XCTFail("Should have thrown")
        } catch {}
        let left = try FileManager.default.contentsOfDirectory(atPath: MediaImporter.directory(in: folder).path)
        XCTAssertEqual(left, [])
    }

    func testPersonCutoutNeverBreaksTheFrame() async throws {
        var layer = layer(try await steps())
        layer.effects = [EffectInstance(.personMatte, layerSize: CGSize(width: 320, height: 240))]
        // No person here. Devices that can't look for one leave the picture alone.
        let color = try await pixel(layer, 220, 120, time: 0.1)
        XCTAssertTrue(color[1] < 110, "\(color)")
    }

    func testFootageIsSaved() throws {
        var layer = layer(FootageContent(fileName: "a.mov", kind: .video, width: 10, height: 20, duration: 3, frameRate: 30))
        layer.tracks = [MotionTrack(name: "Point 1", kind: .point, origin: .zero, frames: [.init(time: 0, x: 1, y: 2)])]
        XCTAssertEqual(try JSONDecoder().decode(Layer.self, from: JSONEncoder().encode(layer)), layer)
    }
}
