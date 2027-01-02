import Foundation

enum MaskMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, add, subtract, intersect, lighten, darken, difference

    var id: Self { self }
    var title: String { rawValue.capitalized }

    /// The case number in `Mask.metal`.
    var shaderIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// How much of the layer shows before the first mask is applied.
    var startsFull: Bool { [.subtract, .intersect, .darken].contains(self) }
}

/// An outline that decides which part of a layer shows.
struct Mask: ParameterOwner, Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var mode = MaskMode.add
    var isInverted = false
    var label = LayerLabel.yellow
    /// Parameters missing here use their defaults.
    var values: [String: EffectValue] = [:]

    init(name: String, path: PathShape, label: LayerLabel = .yellow) {
        self.name = name
        self.label = label
        values["path"] = .path(AnimatableProperty(path))
    }

    var parameters: [EffectParameter] {
        [
            .path("path", "Path"),
            .vector("feather", "Feather", unit: "px", step: 0.5),
            .percent("opacity", "Opacity", 100),
            .number("expansion", "Expansion", 0, -5000...5000, unit: "px", step: 0.5)
        ]
    }

    var pathProperty: AnimatableProperty<PathShape> {
        if case .path(let property) = values["path"] { property } else { AnimatableProperty(PathShape()) }
    }

    /// Open outlines enclose nothing, so they mask nothing.
    var isActive: Bool {
        mode != .none && (pathProperty.baseValue.hasArea || pathProperty.keyframes.contains { $0.value.hasArea })
    }
}

/// Uses another layer's picture to decide where this one shows.
struct TrackMatte: Codable, Equatable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case alpha, alphaInverted, luma, lumaInverted

        var id: Self { self }

        var title: String {
            switch self {
            case .alpha: "Alpha"
            case .alphaInverted: "Alpha Inverted"
            case .luma: "Luma"
            case .lumaInverted: "Luma Inverted"
            }
        }

        /// The case number in `Mask.metal`.
        var shaderIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    }

    var layerID: UUID
    var kind = Kind.alpha
}

extension Layer {
    var hasActiveMasks: Bool { masks.contains(where: \.isActive) }

    mutating func updateMask(_ id: UUID, _ change: (inout Mask) -> Void) {
        guard let index = masks.firstIndex(where: { $0.id == id }) else { return }
        change(&masks[index])
    }
}

extension Composition {
    /// Chooses the layer's matte and hides the layer it comes from. A matte nobody uses any more shows again.
    mutating func setMatte(_ matte: TrackMatte?, of id: UUID) {
        let old = layer(id)?.matte?.layerID
        updateLayer(id) { $0.matte = matte }
        if let old, old != matte?.layerID, !layers.contains(where: { $0.matte?.layerID == old }) {
            updateLayer(old) { $0.isVisible = true }
        }
        if let matte, matte.layerID != old { updateLayer(matte.layerID) { $0.isVisible = false } }
    }
}
