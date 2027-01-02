import Foundation

extension EditorModel {
    /// Adds a preset's animators, with their animation starting at the playhead.
    func applyTextPreset(_ preset: TextPreset, to layerID: UUID) {
        editLayer(layerID, "Apply \(preset.name)") { $0.apply(preset, at: $0.layerTime(at: time)) }
    }

    /// Adds an animator with one property and a selector, ready to be animated.
    func addAnimator(_ property: EffectParameter, to layerID: UUID) {
        editLayer(layerID, "Add \(property.title) Animator") { layer in
            var animator = TextAnimator(name: property.title, selectors: [TextSelector(kind: .range)])
            animator.addProperty(property.id)
            layer.textAnimation.animators.append(animator)
            if TextAnimator.depthProperties.contains(property.id) { layer.setPerCharacter3D(true) }
        }
    }

    func editAnimator(_ id: UUID, on layerID: UUID, _ name: String, _ change: (inout TextAnimator) -> Void) {
        editLayer(layerID, name) { $0.textAnimation.updateAnimator(id, change) }
    }

    func moveAnimator(_ id: UUID, by offset: Int, on layerID: UUID) {
        editLayer(layerID, "Reorder Animators") {
            let animators = $0.textAnimation.animators
            guard let index = animators.firstIndex(where: { $0.id == id }),
                  animators.indices.contains(index + offset) else { return }
            $0.textAnimation.animators.swapAt(index, index + offset)
        }
    }

    func duplicateAnimator(_ id: UUID, on layerID: UUID) {
        editLayer(layerID, "Duplicate Animator") {
            guard let index = $0.textAnimation.animators.firstIndex(where: { $0.id == id }) else { return }
            $0.textAnimation.animators.insert($0.textAnimation.animators[index].copied(), at: index + 1)
        }
    }

    func removeAnimator(_ id: UUID, from layerID: UUID) {
        editLayer(layerID, "Remove Animator") { $0.textAnimation.animators.removeAll { $0.id == id } }
    }
}

extension TextAnimator {
    /// The same animator with identities of its own.
    func copied() -> TextAnimator {
        var copy = self
        copy.id = UUID()
        for index in copy.selectors.indices { copy.selectors[index].id = UUID() }
        return copy
    }
}

extension Layer {
    /// Characters can only leave the layer's plane when the layer itself is 3D.
    mutating func setPerCharacter3D(_ isOn: Bool) {
        textAnimation.isPerCharacter3D = isOn
        if isOn { transform.is3D = true }
    }
}
