import Foundation

enum LayerContent: Codable, Hashable, Sendable {
    case solid(color: RGBA, width: Int, height: Int)
    case shape(ShapeContent)
    case text(TextContent)
    case null
    case adjustment
    case precomp(compositionID: UUID)
    case camera

    /// Whether the layer itself puts pixels on screen.
    var isDrawable: Bool {
        switch self {
        case .solid, .shape, .text, .precomp: true
        case .null, .adjustment, .camera: false
        }
    }

    /// Nulls and cameras have no picture to change.
    var supportsEffects: Bool { isDrawable || self == .adjustment }

    var symbolName: String {
        switch self {
        case .solid: "square.fill"
        case .shape: "star.fill"
        case .text: "textformat"
        case .null: "dot.squareshape"
        case .adjustment: "circle.lefthalf.filled"
        case .precomp: "square.stack.3d.up.fill"
        case .camera: "video.fill"
        }
    }
}

struct ShapeContent: Codable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case rectangle, roundedRectangle, ellipse, polygon, star

        var title: String {
            switch self {
            case .rectangle: "Rectangle"
            case .roundedRectangle: "Rounded Rectangle"
            case .ellipse: "Ellipse"
            case .polygon: "Polygon"
            case .star: "Star"
            }
        }
    }

    var kind: Kind
    var width: Double
    var height: Double
    var fill: RGBA
}

struct TextContent: Codable, Hashable, Sendable {
    var string: String
    var fontSize: Double
    var color: RGBA
}
