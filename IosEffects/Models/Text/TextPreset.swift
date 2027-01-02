import Foundation

/// A ready-made text animation.
struct TextPreset: Identifiable {
    enum Group: String, CaseIterable, Identifiable {
        case entrance, loop, exit

        var id: Self { self }
        var title: String {
            switch self {
            case .entrance: "In"
            case .loop: "Loop"
            case .exit: "Out"
            }
        }
    }

    var name: String
    var note: String
    var group: Group
    /// Keyframes count from zero. Distances suit text 100 pixels tall.
    var animators: [TextAnimator]
    var pivot = TextAnimation.Pivot.character
    var isPerCharacter3D = false

    var id: String { name }

    /// Animators for text of any size, starting at `layerTime`.
    func makeAnimators(fontSize: Double, at layerTime: Double) -> [TextAnimator] {
        let size = fontSize / 100
        return animators.map {
            var animator = $0.copied()
            for parameter in animator.parameters {
                let scales = switch parameter.kind {
                case .vector(_, "", _), .number(_, _, "px", _): true
                default: false
                }
                animator.values[parameter.id] = animator.values[parameter.id]?
                    .adapted(offset: layerTime, scale: scales ? [size] : [1])
            }
            for index in animator.selectors.indices {
                animator.selectors[index].values = animator.selectors[index].values.mapValues {
                    $0.adapted(offset: layerTime)
                }
            }
            return animator
        }
    }
}

extension Layer {
    /// Adds a preset on top of any animation that's already there.
    mutating func apply(_ preset: TextPreset, at layerTime: Double) {
        guard case .text(let text) = content else { return }
        if preset.pivot != .character || !textAnimation.isActive { textAnimation.pivot = preset.pivot }
        textAnimation.animators += preset.makeAnimators(fontSize: text.fontSize, at: layerTime)
        if preset.isPerCharacter3D { setPerCharacter3D(true) }
    }
}
