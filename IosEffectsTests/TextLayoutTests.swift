import CoreText
import XCTest
@testable import IosEffects

final class TextLayoutTests: XCTestCase {
    private func text(_ string: String, _ change: (inout TextContent) -> Void = { _ in }) -> TextContent {
        var content = TextContent(string: string, fontSize: 100, color: .white)
        change(&content)
        return content
    }

    private func layout(_ string: String, _ change: (inout TextContent) -> Void = { _ in }) -> TextLayout {
        TextLayout.layout(for: text(string, change))
    }

    func testCharactersWordsAndLines() {
        let result = layout("Hi you\nBob")
        XCTAssertEqual(result.characters.count, 9)
        XCTAssertEqual(result.characters.map(\.line), [0, 0, 0, 0, 0, 0, 1, 1, 1])
        XCTAssertEqual(result.characters.map(\.word), [0, 0, 0, 1, 1, 1, 2, 2, 2])
        XCTAssertEqual(result.characters.map(\.isSpace), [false, false, true] + Array(repeating: false, count: 6))
        XCTAssertEqual(result.lines, [Array(0...5), Array(6...8)])
    }

    func testEmojiCountsAsOneCharacter() {
        XCTAssertEqual(layout("A👨‍👩‍👧B").characters.count, 3)
        XCTAssertNotNil(layout("👨‍👩‍👧").inkBounds)
    }

    func testEmptyAndBlankTextIsSafe() {
        XCTAssertNil(layout("").inkBounds)
        XCTAssertNil(layout("  ").inkBounds)
        XCTAssertEqual(layout("A\n\nB\n").lines.count, 4)
    }

    func testAlignment() throws {
        func edges(_ alignment: TextContent.Alignment) throws -> (first: Double, last: Double, width: Double) {
            let result = layout("WWWW\nW") { $0.alignment = alignment }
            let last = try XCTUnwrap(result.characters.last)
            return (last.x, last.x + last.width, result.size.width)
        }
        let margin = TextLayout.margin
        XCTAssertEqual(try edges(.left).first, margin, accuracy: 0.5)
        let right = try edges(.right)
        XCTAssertEqual(right.last, right.width - margin, accuracy: 1.5)
        let center = try edges(.center)
        XCTAssertEqual((center.first + center.last) / 2, center.width / 2, accuracy: 1.5)
    }

    func testTrackingSpreadsLettersWithoutTrailingSpace() {
        let plain = layout("HHH"), wide = layout("HHH") { $0.tracking = 500 }
        XCTAssertEqual(wide.size.width - plain.size.width, 100, accuracy: 6)
        XCTAssertEqual(wide.characters[0].width, plain.characters[0].width, accuracy: 3)
    }

    func testLeading() {
        let result = layout("A\nB") { $0.leading = 250 }
        XCTAssertEqual(result.characters[1].baseline - result.characters[0].baseline, 250, accuracy: 0.01)
        XCTAssertGreaterThan(result.size.height, 250)
    }

    func testBoxWrapsAndCutsOff() {
        let string = "one two three four five six"
        let roomy = layout(string) { $0.box = Vec2(x: 320, y: 2000) }
        XCTAssertGreaterThan(roomy.lines.count, 2)
        XCTAssertFalse(roomy.isCutOff)
        XCTAssertEqual(roomy.size.width, 336)
        for character in roomy.characters where !character.isSpace {
            XCTAssertLessThanOrEqual(character.x + character.width, 320 + TextLayout.margin + 1)
        }
        let short = layout(string) { $0.box = Vec2(x: 320, y: 130) }
        XCTAssertEqual(short.lines.count, 1)
        XCTAssertTrue(short.isCutOff)
    }

    func testJustifiedLinesReachBothEdges() throws {
        let result = layout("aa bb cc dd ee ff gg hh") { $0.box = Vec2(x: 400, y: 2000); $0.alignment = .justified }
        let line = try XCTUnwrap(result.lines.first).filter { !result.characters[$0].isSpace }
        let last = result.characters[try XCTUnwrap(line.last)]
        XCTAssertEqual(last.x + last.width, 400 + TextLayout.margin, accuracy: 2)
    }

    func testStrokeWidensWhatIsPainted() throws {
        let plain = try XCTUnwrap(layout("H").inkBounds)
        let stroked = try XCTUnwrap(layout("H") { $0.strokeWidth = 20 }.inkBounds)
        XCTAssertEqual(stroked.width - plain.width, 20, accuracy: 0.01)
    }

    func testFontNames() {
        func name(_ font: String) -> String { CTFontCopyPostScriptName(FontName.font(font, size: 20)) as String }
        XCTAssertEqual(name("Helvetica"), "Helvetica")
        XCTAssertEqual(name("NotARealFont"), name(FontName.standard))
        XCTAssertNotEqual(name("system.rounded.bold"), name("system.bold"))
        XCTAssertNotEqual(name("system.light"), name("system.bold"))
        XCTAssertEqual(FontName.title("system.serif.heavy"), "System Serif Heavy")
    }

    @MainActor
    func testImportingAFont() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bad = folder.appending(path: "bad.ttf")
        try Data("not a font".utf8).write(to: bad)
        let library = FontLibrary(directory: folder.appending(path: "Fonts"))
        XCTAssertThrowsError(try library.importFont(from: bad))
        XCTAssertTrue(library.imported.isEmpty)
        XCTAssertGreaterThan(library.installed.count, 20)

        let font = CTFontDescriptorCreateWithNameAndSize("Helvetica" as CFString, 12)
        guard let source = CTFontDescriptorCopyAttribute(font, kCTFontURLAttribute) as? URL,
              FileManager.default.isReadableFile(atPath: source.path) else { throw XCTSkip("No font file to copy") }
        let name = try library.importFont(from: source)
        XCTAssertFalse(name.isEmpty)
        XCTAssertEqual(library.imported.count, 1)
        XCTAssertEqual(FontLibrary(directory: folder.appending(path: "Fonts")).imported.count, 1)
        try library.remove(library.imported[0].url)
        XCTAssertTrue(library.imported.isEmpty)
    }

    func testOlderTextStillOpens() throws {
        let old = #"{"string":"Hi","fontSize":40,"color":{"r":1,"g":1,"b":1,"a":1}}"#
        let content = try JSONDecoder().decode(TextContent.self, from: Data(old.utf8))
        XCTAssertEqual(content, TextContent(string: "Hi", fontSize: 40, color: .white))
        let new = text("Hi") { $0.box = Vec2(x: 10, y: 20); $0.leading = 30; $0.strokeWidth = 2; $0.font = "Georgia" }
        XCTAssertEqual(try JSONDecoder().decode(TextContent.self, from: JSONEncoder().encode(new)), new)
    }
}
