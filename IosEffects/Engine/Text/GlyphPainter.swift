import CoreText
import Foundation

/// Draws glyphs into a bitmap whose y axis points down.
enum GlyphPainter {
    static func paint(_ layout: TextLayout, _ content: TextContent, in context: CGContext) {
        for paint in content.paints {
            let color = paint == .fill ? content.color : content.strokeColor
            for glyph in layout.characters.flatMap(\.glyphs) {
                self.paint(glyph, paint, color: color, strokeWidth: content.strokeWidth, in: context)
            }
        }
    }

    static func paint(_ glyph: TextLayout.Glyph, _ paint: TextContent.Paint, color: RGBA, strokeWidth: Double,
                      in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: glyph.origin.x, y: glyph.origin.y)
        context.scaleBy(x: 1, y: -1)
        switch paint {
        case .fill:
            context.textMatrix = .identity
            context.setFillColor(color.cgColor)
            // Emoji bring their own colors and only follow the opacity.
            if hasColor(glyph.font) { context.setAlpha(color.a) }
            var id = glyph.id
            var origin = CGPoint.zero
            CTFontDrawGlyphs(glyph.font, &id, &origin, 1, context)
        case .stroke:
            guard let path = CTFontCreatePathForGlyph(glyph.font, glyph.id, nil) else { return }
            // Some fonts build letters from overlapping pieces, which would show up as seams.
            context.addPath(path.normalized(using: .winding))
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(strokeWidth)
            context.setLineJoin(.round)
            context.strokePath()
        }
    }

    static func hasColor(_ font: CTFont) -> Bool { CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs) }
}
