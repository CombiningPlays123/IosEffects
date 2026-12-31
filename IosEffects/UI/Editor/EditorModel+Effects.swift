import Foundation

extension EditorModel {
    func addEffect(_ definition: EffectDefinition, to layerID: UUID) {
        guard let layer = composition.layer(layerID), layer.content.supportsEffects,
              let size = project.size(of: layer, in: composition) else { return }
        editLayer(layerID, "Add \(definition.title)") {
            $0.effects.append(EffectInstance(definition, layerSize: size))
        }
    }

    func removeEffect(_ id: UUID, from layerID: UUID) {
        editLayer(layerID, "Remove Effect") { $0.effects.removeAll { $0.id == id } }
    }

    func duplicateEffect(_ id: UUID, on layerID: UUID) {
        editLayer(layerID, "Duplicate Effect") {
            guard let index = $0.effects.firstIndex(where: { $0.id == id }) else { return }
            var copy = $0.effects[index]
            copy.id = UUID()
            $0.effects.insert(copy, at: index + 1)
        }
    }

    func resetEffect(_ id: UUID, on layerID: UUID) {
        guard let layer = composition.layer(layerID), let size = project.size(of: layer, in: composition) else { return }
        editLayer(layerID, "Reset Effect") {
            guard let index = $0.effects.firstIndex(where: { $0.id == id }),
                  let definition = $0.effects[index].definition else { return }
            $0.effects[index].values = EffectInstance(definition, layerSize: size).values
        }
    }

    /// Moves one effect to where another one is.
    func moveEffect(_ id: UUID, onto target: UUID, layerID: UUID) {
        editLayer(layerID, "Reorder Effects") { $0.moveEffect(id, onto: target) }
    }

    func setEffectValue(_ value: EffectValue, for key: EffectParameterKey, on layerID: UUID, mergeKey: String? = nil) {
        editLayer(layerID, "Change Effect", mergeKey: mergeKey) { $0.setValue(value, for: key) }
    }
}
