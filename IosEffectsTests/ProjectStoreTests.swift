import XCTest
@testable import IosEffects

@MainActor
final class ProjectStoreTests: XCTestCase {
    private func makeStore() throws -> (store: ProjectStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return (ProjectStore(directory: directory), directory)
    }

    private let settings = CompositionSettings(width: 1080, height: 1920)

    func testProjectSurvivesSaveAndLoad() throws {
        let store = try makeStore().store
        let url = try store.create(name: "Edit", settings: settings)
        var project = try store.load(url)

        var layer = Layer(name: "Red", content: .solid(color: RGBA(hex: 0xFF0000), width: 100, height: 100),
                          transform: LayerTransform(anchorPoint: .zero, position: Vec3(x: 5, y: 6)),
                          inPoint: 0, outPoint: 5)
        var keyframe = Keyframe(time: 1, value: Vec3(x: 1, y: 2))
        keyframe.applyEasyEase()
        keyframe.tangentOut = Vec3(x: 9, y: 9)
        layer.transform.position.insert(keyframe)
        project.compositions[0].layers = [layer]

        try store.save(project, to: url)
        XCTAssertEqual(try store.load(url).compositions, project.compositions)
    }

    func testDuplicateNamesAndUnsafeCharactersGetTheirOwnFiles() throws {
        let store = try makeStore().store
        let first = try store.create(name: "a/b", settings: settings)
        let second = try store.create(name: "a/b", settings: settings)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(store.listings.map(\.name), ["a/b", "a/b"])
    }

    func testRenameDuplicateAndDelete() throws {
        let store = try makeStore().store
        try store.create(name: "One", settings: settings)
        try store.rename(XCTUnwrap(store.listings.first).url, to: "Two")
        XCTAssertEqual(store.listings.map(\.name), ["Two"])
        XCTAssertEqual(store.listings.first?.url.lastPathComponent, "Two.iefx")

        try store.duplicate(XCTUnwrap(store.listings.first).url)
        XCTAssertEqual(Set(store.listings.map(\.name)), ["Two", "Two copy"])
        XCTAssertEqual(Set(store.listings.compactMap(\.project?.id)).count, 2)

        for listing in store.listings { try store.delete(listing.url) }
        XCTAssertTrue(store.listings.isEmpty)
    }

    func testBlankNameIsRejected() throws {
        XCTAssertThrowsError(try makeStore().store.create(name: "  ", settings: settings))
    }

    func testDamagedProjectIsListedInsteadOfHidden() throws {
        let (store, directory) = try makeStore()
        try FileManager.default.createDirectory(at: directory.appending(path: "Broken.iefx"),
                                                withIntermediateDirectories: true)
        try store.refresh()
        XCTAssertEqual(store.listings.map(\.name), ["Broken"])
        XCTAssertNil(store.listings.first?.project)
    }

    func testSettingsAreClampedToSupportedRange() {
        let project = Project(name: "Big", settings: CompositionSettings(width: 0, height: 99_999, duration: 0))
        let result = project.mainComposition?.settings
        XCTAssertEqual(result?.width, 16)
        XCTAssertEqual(result?.height, 8192)
        XCTAssertEqual(result?.duration, 0.1)
    }
}
