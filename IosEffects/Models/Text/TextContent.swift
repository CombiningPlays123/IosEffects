import Foundation

struct TextContent: Codable, Hashable, Sendable {
    enum Alignment: String, Codable, CaseIterable, Sendable {
        case left, center, right, justified

        var title: String { rawValue.capitalized }
        var symbolName: String { self == .justified ? "text.justify" : "text.align\(rawValue)" }
    }

    var string: String
    var fontSize: Double
    var color: RGBA
    /// See `FontName`.
    var font = FontName.standard
    /// Extra space after each character, in thousandths of the font size.
    var tracking = 0.0
    /// Pixels from one baseline to the next. `nil` uses the font's own line height.
    var leading: Double?
    var hasFill = true
    var strokeColor = RGBA.black
    /// Pixels. The line is centered on the letters' edges.
    var strokeWidth = 0.0
    var isStrokeOnTop = false
    var alignment = Alignment.center
    /// Size of a paragraph box that text wraps inside. `nil` lets lines run as long as they like.
    var box: Vec2?
}

extension TextContent {
    /// Fields added after a project was saved fall back to their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(string: try c.decode(String.self, forKey: .string),
                  fontSize: try c.decode(Double.self, forKey: .fontSize),
                  color: try c.decode(RGBA.self, forKey: .color))
        font = try c.decodeIfPresent(String.self, forKey: .font) ?? font
        tracking = try c.decodeIfPresent(Double.self, forKey: .tracking) ?? tracking
        leading = try c.decodeIfPresent(Double.self, forKey: .leading)
        hasFill = try c.decodeIfPresent(Bool.self, forKey: .hasFill) ?? hasFill
        strokeColor = try c.decodeIfPresent(RGBA.self, forKey: .strokeColor) ?? strokeColor
        strokeWidth = try c.decodeIfPresent(Double.self, forKey: .strokeWidth) ?? strokeWidth
        isStrokeOnTop = try c.decodeIfPresent(Bool.self, forKey: .isStrokeOnTop) ?? isStrokeOnTop
        alignment = try c.decodeIfPresent(Alignment.self, forKey: .alignment) ?? alignment
        box = try c.decodeIfPresent(Vec2.self, forKey: .box)
    }

    var size: CGSize { TextLayout.layout(for: self).size }

    /// What gets painted, from back to front.
    enum Paint { case fill, stroke }
    var paints: [Paint] {
        let stroke: [Paint] = strokeWidth > 0 ? [.stroke] : []
        let fill: [Paint] = hasFill ? [.fill] : []
        return isStrokeOnTop ? fill + stroke : stroke + fill
    }
}
