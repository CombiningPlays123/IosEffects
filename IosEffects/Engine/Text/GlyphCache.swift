import CoreText
import Metal

/// White pictures of single glyphs, tinted as they're drawn. Each has its own texture so that blurring one
/// never picks up its neighbors.
@MainActor
final class GlyphCache {
    private struct Key: Hashable {
        var font: CTFont
        var glyph: CGGlyph
        /// `nil` for the fill.
        var strokeWidth: Double?
    }

    private static let maxTextureSize = 2048.0
    private static let byteLimit = 128 * 1024 * 1024

    private let rasterizer: SourceRasterizer
    /// `nil` records a glyph with nothing to draw.
    private var cache: [Key: SourceRasterizer.Picture?] = [:]
    private var bytes = 0

    init(rasterizer: SourceRasterizer) { self.rasterizer = rasterizer }

    /// The picture's frame is relative to the glyph's own origin.
    func picture(of glyph: TextLayout.Glyph, _ paint: TextContent.Paint, strokeWidth: Double) -> SourceRasterizer.Picture? {
        let key = Key(font: glyph.font, glyph: glyph.id, strokeWidth: paint == .stroke ? strokeWidth : nil)
        if let known = cache[key] { return known }
        var atZero = glyph
        atZero.origin = .zero
        var picture: SourceRasterizer.Picture?
        if let frame = TextLayout.inkBounds(of: atZero, strokeWidth: paint == .stroke ? strokeWidth : 0),
           let texture = rasterizer.draw(frame, maxSide: Self.maxTextureSize, { context in
               GlyphPainter.paint(atZero, paint, color: .white, strokeWidth: strokeWidth, in: context)
           }) {
            picture = SourceRasterizer.Picture(texture: texture, frame: frame)
            // Mipmaps add a third.
            let size = texture.width * texture.height * 4 * 4 / 3
            if bytes + size > Self.byteLimit {
                cache.removeAll()
                bytes = 0
            }
            bytes += size
        }
        cache[key] = .some(picture)
        return picture
    }
}
