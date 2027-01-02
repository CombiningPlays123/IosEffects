import Foundation

struct Project: Codable, Equatable, Identifiable, Sendable {
    /// Raise this when an older app version could no longer read the file correctly.
    static let currentFormatVersion = 1

    var formatVersion = Project.currentFormatVersion
    var id = UUID()
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var compositions: [Composition]
    var mainCompositionID: UUID

    init(name: String, settings: CompositionSettings, now: Date = Date()) {
        let main = Composition(name: "Main", settings: settings.clamped)
        self.name = name
        createdAt = now
        modifiedAt = now
        compositions = [main]
        mainCompositionID = main.id
    }

    var mainComposition: Composition? {
        compositions.first { $0.id == mainCompositionID }
    }
}

extension Project {
    func composition(_ id: UUID) -> Composition? { compositions.first { $0.id == id } }

    mutating func updateComposition(_ id: UUID, _ change: (inout Composition) -> Void) {
        guard let index = compositions.firstIndex(where: { $0.id == id }) else { return }
        change(&compositions[index])
    }

    /// Moves a layer, with everything on it, into a new composition and leaves a precomp layer in its place.
    @discardableResult
    mutating func precompose(_ layerID: UUID, in compositionID: UUID) -> UUID? {
        guard let composition = composition(compositionID), var inner = composition.layer(layerID) else { return nil }
        let settings = composition.settings
        let center = Vec3(x: Double(settings.width) / 2, y: Double(settings.height) / 2)

        var outer = Layer(name: "\(inner.name) Comp", content: .null,
                          transform: LayerTransform(anchorPoint: center, position: center),
                          inPoint: inner.inPoint, outPoint: inner.outPoint)
        outer.label = inner.label
        inner.parentID = nil
        // The matte stays behind with the other layers, so the new layer uses it instead.
        outer.matte = inner.matte
        inner.matte = nil
        inner.isVisible = true
        outer.isVisible = composition.layer(layerID)?.isVisible ?? true
        let nested = Composition(name: outer.name, settings: settings, layers: [inner])
        outer.content = .precomp(compositionID: nested.id)
        compositions.append(nested)

        updateComposition(compositionID) { comp in
            comp.insert(outer, above: layerID)
            for index in comp.layers.indices where comp.layers[index].matte?.layerID == layerID {
                comp.layers[index].matte?.layerID = outer.id
            }
            comp.removeLayer(layerID)
        }
        return outer.id
    }
}
