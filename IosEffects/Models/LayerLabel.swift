import Foundation

/// Timeline color tags.
enum LayerLabel: String, Codable, CaseIterable, Identifiable, Sendable {
    case red, orange, yellow, green, teal, blue, purple, pink, gray

    var id: Self { self }
    var title: String { rawValue.capitalized }
}
