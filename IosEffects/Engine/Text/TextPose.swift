import Foundation
import simd

/// One character at one moment, after every animator has had its say.
struct CharacterPose {
    /// Index into the layout's characters.
    var index: Int
    /// Moves the character from where the layout put it, in layer space.
    var matrix: double4x4
    /// What the character turns around, before its own movement.
    var pivot: SIMD3<Double>
    /// Where the pivot ends up.
    var center: SIMD3<Double>
    var opacity: Double
    var fill: RGBA
    var stroke: RGBA
    /// Layer pixels.
    var blur: Double
}

extension TextAnimation {
    /// Where each character is and how it looks. Characters that can't be seen are left out.
    func poses(of layout: TextLayout, content: TextContent, layer: Layer, geometry: LayerGeometry) -> [CharacterPose] {
        struct Change {
            var position = SIMD3<Double>.zero
            var anchor = SIMD3<Double>.zero
            var scale = SIMD3<Double>(repeating: 1)
            var rotation = SIMD3<Double>.zero
            var skew = 0.0
            var opacity = 1.0
            var tracking = 0.0
            var blur = 0.0
            var fill: SIMD4<Double>
            var stroke: SIMD4<Double>
        }
        func vector(_ color: RGBA) -> SIMD4<Double> { SIMD4(color.r, color.g, color.b, color.a) }
        func color(_ v: SIMD4<Double>) -> RGBA { RGBA(r: v.x, g: v.y, b: v.z, a: v.w) }

        let characters = layout.characters
        var changes = Array(repeating: Change(fill: vector(content.color), stroke: vector(content.strokeColor)),
                            count: characters.count)
        for (number, animator) in animators.enumerated() where animator.isEnabled && !animator.values.isEmpty {
            let amounts = animator.amounts(for: layout, layer: layer, geometry: geometry, number: number)
            let values = EffectValues(animator, layer: layer, geometry: geometry)
            func has(_ id: String) -> Bool { animator.values[id] != nil }
            let scale: SIMD3<Double> = values.vector("scale") / 100
            let rotation = SIMD3<Double>(values.number("rotationX"), values.number("rotationY"),
                                         values.number("rotation"))
            let fill = SIMD4<Double>(values.color("fillColor")), stroke = SIMD4<Double>(values.color("strokeColor"))
            for index in changes.indices {
                let amount = amounts[index]
                changes[index].position += values.vector("position") * amount
                changes[index].anchor += values.vector("anchorPoint") * amount
                if has("scale") { changes[index].scale *= 1 + (scale - 1) * amount }
                changes[index].rotation += rotation * amount
                changes[index].skew += values.number("skew") * amount.x
                if has("opacity") {
                    changes[index].opacity *= max(1 + (values.number("opacity") / 100 - 1) * amount.x, 0)
                }
                changes[index].tracking += values.number("tracking") / 1000 * content.fontSize * amount.x
                changes[index].blur += values.number("blur") * amount.x
                let mix = amount.x.clamped(to: 0...1)
                if has("fillColor") {
                    changes[index].fill += (fill - changes[index].fill) * mix
                }
                if has("strokeColor") {
                    changes[index].stroke += (stroke - changes[index].stroke) * mix
                }
            }
        }

        // Tracking pushes along everything after it, and the line stays aligned.
        var shifts = Array(repeating: 0.0, count: characters.count)
        for line in layout.lines {
            let total = line.dropLast().reduce(0) { $0 + changes[$1].tracking }
            var shift = -total * content.alignment.factor
            for index in line {
                shifts[index] = shift
                shift += changes[index].tracking
            }
        }

        let pivots = self.pivots(layout, fontSize: content.fontSize, shifts: shifts)
        let is3D = layer.isPerCharacter3D
        return characters.indices.compactMap { index in
            guard !characters[index].isSpace, changes[index].opacity > 0.0005 else { return nil }
            var change = changes[index]
            if !is3D {
                change.position.z = 0
                change.anchor.z = 0
                change.scale.z = 1
                change.rotation.x = 0
                change.rotation.y = 0
            }
            let pivot = pivots[index]
            var skew = matrix_identity_double4x4
            skew[1].x = -tan(change.skew.clamped(to: -85...85) * .pi / 180)
            let shift = SIMD3<Double>(shifts[index], 0, 0)
            var matrix = double4x4.translation(pivot + change.position)
            matrix *= double4x4.rotation(degrees: change.rotation.x, axis: SIMD3(1, 0, 0))
            matrix *= double4x4.rotation(degrees: change.rotation.y, axis: SIMD3(0, 1, 0))
            matrix *= double4x4.rotation(degrees: change.rotation.z, axis: SIMD3(0, 0, 1))
            matrix *= skew
            matrix *= double4x4.scale(change.scale)
            matrix *= double4x4.translation(shift - pivot - change.anchor)
            return CharacterPose(index: index, matrix: matrix, pivot: pivot, center: pivot + change.position,
                                 opacity: min(change.opacity, 1),
                                 fill: color(change.fill), stroke: color(change.stroke), blur: max(change.blur, 0))
        }
    }

    private func pivots(_ layout: TextLayout, fontSize: Double, shifts: [Double]) -> [SIMD3<Double>] {
        let characters = layout.characters
        func group(_ index: Int) -> Int {
            switch pivot {
            case .character: index
            case .word: characters[index].word
            case .line: characters[index].line
            case .all: 0
            }
        }
        var boxes: [Int: (left: Double, right: Double, top: Double, bottom: Double)] = [:]
        for (index, character) in characters.enumerated() where !character.isSpace || pivot == .character {
            let left = character.x + shifts[index], right = left + character.width
            let box = boxes[group(index)] ?? (left, right, character.baseline, character.baseline)
            boxes[group(index)] = (min(box.left, left), max(box.right, right),
                                   min(box.top, character.baseline), max(box.bottom, character.baseline))
        }
        let lift = pivotHeight / 100 * fontSize
        return characters.indices.map { index in
            guard let box = boxes[group(index)] else { return .zero }
            return SIMD3((box.left + box.right) / 2, (box.top + box.bottom) / 2 - lift, 0)
        }
    }
}
