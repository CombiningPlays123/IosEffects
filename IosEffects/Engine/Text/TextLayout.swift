import CoreText
import Foundation
import simd

/// Where every character of a text layer sits, in layer pixels with y pointing down.
final class TextLayout: @unchecked Sendable {
    struct Glyph {
        var font: CTFont
        var id: CGGlyph
        /// Where the glyph's baseline starts.
        var origin: SIMD2<Double>
    }

    struct Character {
        var glyphs: [Glyph] = []
        var line = 0
        var word = 0
        var isSpace = false
        /// Left edge and width of the space the character takes up, without tracking.
        var x = 0.0
        var width = 0.0
        var baseline = 0.0
    }

    /// Room around the text box, so the outline in the viewer doesn't touch the letters.
    static let margin = 8.0

    /// In reading order.
    private(set) var characters: [Character] = []
    /// Indices into `characters` for each line, from left to right.
    private(set) var lines: [[Int]] = []
    /// The layer's box.
    private(set) var size = CGSize.zero
    /// Everything that gets painted. Letters can reach outside the box. `nil` when nothing shows.
    private(set) var inkBounds: CGRect?
    /// A paragraph box was too short for all of its text.
    private(set) var isCutOff = false
    private(set) var lineHeight = 0.0

    private struct BrokenLine {
        struct Placed {
            var font: CTFont
            var id: CGGlyph
            /// From the start of the line, with y pointing up.
            var position: SIMD2<Double>
            /// The glyph's own width, without tracking or justification.
            var width: Double
            /// Where its character is in the text, in UTF-16 units.
            var index: Int
        }

        var glyphs: [Placed] = []
        /// The stretch the line fills, without the spaces it ends with.
        var start = 0.0
        var width = 0.0

        init(_ line: CTLine, in text: NSString) {
            var isRightToLeft = false
            for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
                let count = CTRunGetGlyphCount(run)
                let attributes = CTRunGetAttributes(run) as NSDictionary
                guard count > 0, let value = attributes[kCTFontAttributeName] else { continue }
                let font = value as! CTFont
                if glyphs.isEmpty { isRightToLeft = CTRunGetStatus(run).contains(.rightToLeft) }
                var ids = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                var advances = [CGSize](repeating: .zero, count: count)
                var indices = [CFIndex](repeating: 0, count: count)
                let all = CFRange(location: 0, length: 0)
                CTRunGetGlyphs(run, all, &ids)
                CTRunGetPositions(run, all, &positions)
                CTRunGetStringIndices(run, all, &indices)
                CTFontGetAdvancesForGlyphs(font, .default, ids, &advances, count)
                for index in 0..<count {
                    glyphs.append(Placed(font: font, id: ids[index],
                                         position: SIMD2(Double(positions[index].x), Double(positions[index].y)),
                                         width: Double(advances[index].width), index: indices[index]))
                }
            }
            let visible = glyphs.filter {
                guard $0.index >= 0, $0.index < text.length,
                      let scalar = Unicode.Scalar(text.character(at: $0.index)) else { return true }
                return !CharacterSet.whitespaces.contains(scalar)
            }
            // Spaces at the front of a line indent it. In right-to-left text the front is on the right.
            if isRightToLeft { start = visible.map(\.position.x).min() ?? 0 }
            width = max((visible.map { $0.position.x + $0.width }.max() ?? start) - start, 0)
        }
    }

    private init(_ content: TextContent) {
        let size = max(content.fontSize, 1)
        let font = FontName.font(content.font, size: size)
        let tracking = content.tracking / 1000 * size
        let ascent = Double(CTFontGetAscent(font))
        lineHeight = ascent + Double(CTFontGetDescent(font) + CTFontGetLeading(font))
        let leading = content.leading ?? lineHeight

        let text = content.string as NSString
        var attributes: [NSAttributedString.Key: Any] = [.init(kCTFontAttributeName as String): font]
        if tracking != 0 { attributes[.init(kCTTrackingAttributeName as String)] = tracking }
        let typesetter = CTTypesetterCreateWithAttributedString(
            NSAttributedString(string: content.string, attributes: attributes))
        let wrapWidth = content.box.map { max($0.x, 1) }

        // Break into lines, one paragraph at a time.
        var broken: [BrokenLine] = []
        var start = 0
        repeat {
            var end = 0, contentsEnd = 0
            text.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0))
            repeat {
                var count = contentsEnd - start
                if let wrapWidth, count > 0 {
                    count = min(max(CTTypesetterSuggestLineBreak(typesetter, start, wrapWidth), 1), count)
                }
                // For a typesetter, a length of zero means "the rest of the text".
                var line = count == 0 ? CTLineCreateWithAttributedString(NSAttributedString())
                    : CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
                let isLast = start + count >= contentsEnd
                if content.alignment == .justified, let wrapWidth, !isLast,
                   let justified = CTLineCreateJustifiedLine(line, 1, wrapWidth) { line = justified }
                broken.append(BrokenLine(line, in: text))
                start += count
            } while start < contentsEnd
            start = end
        } while start < text.length
        if text.length > 0, text.substring(from: text.length - 1).rangeOfCharacter(from: .newlines) != nil {
            broken.append(BrokenLine(CTLineCreateWithAttributedString(NSAttributedString()), in: text))
        }

        if let box = content.box {
            let fitting = max(Int(((box.y - lineHeight) / max(leading, 1) + 1.001).rounded(.down)), 0)
            isCutOff = broken.count > fitting
            broken = Array(broken.prefix(fitting))
        }
        let width = wrapWidth ?? broken.map(\.width).max() ?? 0
        let height = content.box?.y ?? max(lineHeight + Double(broken.count - 1) * leading, 1)
        self.size = CGSize(width: max(width, 1).rounded(.up) + 2 * Self.margin,
                           height: height.rounded(.up) + 2 * Self.margin)

        place(broken, of: content, width: width, ascent: ascent, leading: leading)
        for glyph in characters.flatMap(\.glyphs) {
            let bounds = Self.inkBounds(of: glyph, strokeWidth: content.strokeWidth)
            if let bounds { inkBounds = inkBounds?.union(bounds) ?? bounds }
        }
    }

    private func place(_ broken: [BrokenLine], of content: TextContent, width: Double,
                       ascent: Double, leading: Double) {
        // For every UTF-16 position, the number of its character and word.
        var owners: [(character: Int, word: Int, isSpace: Bool)] = []
        var word = 0
        var wasSpace = false
        for (index, character) in content.string.enumerated() {
            let isSpace = character.isWhitespace
            if wasSpace && !isSpace && index > 0 { word += 1 }
            wasSpace = isSpace
            owners += Array(repeating: (index, word, isSpace), count: character.utf16.count)
        }

        var found: [Int: Character] = [:]
        for (lineIndex, line) in broken.enumerated() {
            let left = Self.margin + (width - line.width) * content.alignment.factor - line.start
            let baseline = Self.margin + ascent + Double(lineIndex) * leading
            for glyph in line.glyphs where owners.indices.contains(glyph.index) {
                let owner = owners[glyph.index]
                let x = left + glyph.position.x
                let right = x + glyph.width
                var character = found[owner.character] ?? Character(
                    line: lineIndex, word: owner.word, isSpace: owner.isSpace, x: x, width: glyph.width,
                    baseline: baseline)
                let end = max(character.x + character.width, right)
                character.x = min(character.x, x)
                character.width = end - character.x
                character.glyphs.append(Glyph(font: glyph.font, id: glyph.id,
                                              origin: SIMD2(x, baseline - glyph.position.y)))
                found[owner.character] = character
            }
        }
        characters = found.sorted { $0.key < $1.key }.map(\.value)
        lines = broken.indices.map { line in
            characters.indices.filter { characters[$0].line == line }.sorted { characters[$0].x < characters[$1].x }
        }
    }

    /// The area a glyph paints, or `nil` for spaces.
    static func inkBounds(of glyph: Glyph, strokeWidth: Double) -> CGRect? {
        var id = glyph.id
        let box = CTFontGetBoundingRectsForGlyphs(glyph.font, .default, &id, nil, 1)
        guard box.width > 0, box.height > 0 else { return nil }
        return CGRect(x: glyph.origin.x + box.minX, y: glyph.origin.y - box.maxY, width: box.width, height: box.height)
            .insetBy(dx: -strokeWidth / 2 - 1, dy: -strokeWidth / 2 - 1)
    }

    // MARK: Cache

    private static let lock = NSLock()
    private static var cache: [TextContent: TextLayout] = [:]

    /// Layers ask for their size all the time, so finished layouts are kept.
    static func layout(for content: TextContent) -> TextLayout {
        var key = content
        // Colors don't move anything.
        key.color = .black
        key.strokeColor = .black
        lock.lock()
        defer { lock.unlock() }
        if let known = cache[key] { return known }
        let layout = TextLayout(key)
        if cache.count >= 64 { cache.removeAll() }
        cache[key] = layout
        return layout
    }

    static func clearCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }
}

extension TextContent.Alignment {
    /// How much of a line's spare room goes on its left.
    var factor: Double {
        switch self {
        case .left, .justified: 0
        case .center: 0.5
        case .right: 1
        }
    }
}
