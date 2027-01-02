import Foundation

/// A video or picture that was copied into the project's `Media` folder.
struct FootageContent: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case video, image
    }

    var fileName: String
    var kind: Kind
    /// Upright pixels.
    var width: Int
    var height: Int
    /// Seconds. Pictures have no end, so theirs is zero.
    var duration = 0.0
    var frameRate = 0.0
}

extension Layer {
    var footage: FootageContent? { if case .footage(let footage) = content { footage } else { nil } }

    /// The moment of its video a layer shows.
    func sourceTime(at compositionTime: Double, geometry: LayerGeometry) -> Double {
        let time = timeRemap.map { geometry.value($0, of: self) } ?? layerTime(at: compositionTime)
        guard let footage, footage.kind == .video else { return time }
        // The first and last frames stay on screen when a layer is longer than its video.
        return time.clamped(to: 0...max(footage.duration - 0.5 / max(footage.frameRate, 1), 0))
    }
}
