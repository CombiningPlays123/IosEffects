import Foundation

enum CompositionPreset: String, CaseIterable, Identifiable {
    case vertical, widescreen, square, custom

    var id: Self { self }

    var title: String {
        switch self {
        case .vertical: "Vertical 9:16"
        case .widescreen: "Wide 16:9"
        case .square: "Square 1:1"
        case .custom: "Custom"
        }
    }

    /// Pixel size, or `nil` when the user types their own.
    var size: (width: Int, height: Int)? {
        switch self {
        case .vertical: (1080, 1920)
        case .widescreen: (1920, 1080)
        case .square: (1080, 1080)
        case .custom: nil
        }
    }

    var detail: String {
        switch self {
        case .vertical: "Shorts, Reels, TikTok"
        case .widescreen: "YouTube, film"
        case .square: "Feed posts"
        case .custom: "Any size"
        }
    }
}
