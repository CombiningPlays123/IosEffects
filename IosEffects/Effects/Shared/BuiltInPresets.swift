import Foundation

/// Looks and hits that ship with the app. Sizes suit a layer 1080 pixels across and scale from there.
enum BuiltInPresets {
    private enum Setting {
        case number(Double)
        /// Seconds and values. Starts fast and settles gently.
        case settle([(Double, Double)])
        /// Seconds and values that jump.
        case jump([(Double, Double)])
        case slide([(Double, Double, Double)])
        case color(UInt32)
        case on
        case option(Int)
        case curve([(Double, Double)])
    }

    static let all: [EffectPreset] = [
        preset("Impact Shake",
               (.shake, ["amplitudeX": .settle([(0, 90), (0.6, 0)]), "amplitudeY": .settle([(0, 110), (0.6, 0)]),
                         "rotation": .settle([(0, 5), (0.6, 0)]), "frequency": .number(14), "edges": .option(1)]),
               (.rgbSplit, ["amount": .settle([(0, 35), (0.45, 0)])])),
        preset("Handheld Camera",
               (.shake, ["amplitudeX": .number(14), "amplitudeY": .number(18), "rotation": .number(0.7),
                         "frequency": .number(1.3), "blur": .number(20), "edges": .option(1), "scales": .on])),
        preset("Zoom Punch",
               (.transform, ["scaleX": .settle([(0, 145), (0.5, 100)]), "scaleY": .settle([(0, 145), (0.5, 100)])]),
               (.radialBlur, ["type": .option(1), "amount": .settle([(0, 35), (0.4, 0)])])),
        preset("Flash Hit",
               (.exposure, ["exposure": .settle([(0, 4), (0.4, 0)])]),
               (.glow, ["threshold": .number(30), "radius": .number(90), "intensity": .settle([(0, 2), (0.5, 0)])])),
        preset("Neon Glow",
               (.deepGlow, ["radius": .number(320), "exposure": .number(0.9), "threshold": .number(20),
                            "usesColor": .on, "color": .color(0xB14CFF)])),
        preset("Dreamy",
               (.glow, ["threshold": .number(35), "radius": .number(110), "intensity": .number(0.45)]),
               (.vibrance, ["vibrance": .number(25)]),
               (.curves, ["rgb": .curve([(0, 0.06), (0.5, 0.55), (1, 1)])])),
        preset("Glitch Burst",
               (.rgbSplit, ["amount": .jump([(0, 45), (0.07, 5), (0.14, 60), (0.2, 12), (0.3, 35), (0.38, 0)])]),
               (.waveWarp, ["type": .option(1), "width": .number(90), "speed": .number(7), "direction": .number(0),
                            "height": .jump([(0, 30), (0.07, 0), (0.14, 55), (0.22, 0), (0.3, 18), (0.38, 0)])]),
               (.exposure, ["exposure": .jump([(0, 1), (0.05, 0), (0.14, 1.4), (0.2, 0)])])),
        preset("Tape Wobble",
               (.waveWarp, ["type": .option(4), "height": .number(5), "width": .number(70), "direction": .number(0),
                            "speed": .number(3)]),
               (.rgbSplit, ["amount": .number(7)]),
               (.directionalBlur, ["length": .number(6)]),
               (.hueSaturation, ["saturation": .number(-20)]),
               (.curves, ["rgb": .curve([(0, 0.08), (0.5, 0.5), (1, 0.93)])])),
        preset("Old Film",
               (.posterizeTime, ["rate": .number(14)]),
               (.tritone, ["highlights": .color(0xFFF1D6), "midtones": .color(0x8A6A48), "shadows": .color(0x140D08)]),
               (.scatter, ["amount": .number(2.5)]),
               (.shake, ["amplitudeX": .number(3), "amplitudeY": .number(9), "rotation": .number(0.2),
                         "frequency": .number(12), "blur": .number(0), "edges": .option(1)])),
        preset("Teal and Orange",
               (.curves, ["rgb": .curve([(0, 0), (0.25, 0.2), (0.75, 0.81), (1, 1)]),
                          "red": .curve([(0, 0), (0.3, 0.24), (0.7, 0.77), (1, 1)]),
                          "blue": .curve([(0, 0.1), (0.4, 0.43), (0.8, 0.73), (1, 0.9)])]),
               (.vibrance, ["vibrance": .number(30)])),
        preset("Faded Print",
               (.curves, ["rgb": .curve([(0, 0.14), (0.5, 0.52), (1, 0.9)])]),
               (.hueSaturation, ["saturation": .number(-30)])),
        preset("Noir",
               (.tint, [:]),
               (.curves, ["rgb": .curve([(0, 0), (0.3, 0.14), (0.7, 0.84), (1, 1)])])),
        preset("Blur In",
               (.gaussianBlur, ["radius": .settle([(0, 120), (0.7, 0)])]),
               (.transform, ["opacity": .settle([(0, 0), (0.5, 100)])])),
        preset("Whip In",
               (.transform, ["position": .slide([(0, -900, 540), (0.5, 540, 540)])]),
               (.directionalBlur, ["length": .settle([(0, 420), (0.45, 0)])])),
        preset("Smoke Reveal",
               (.turbulentDisplace, ["amount": .settle([(0, 280), (1.2, 0)]), "size": .number(110),
                                     "complexity": .number(4)]),
               (.gaussianBlur, ["radius": .settle([(0, 60), (1, 0)])]),
               (.transform, ["opacity": .settle([(0, 0), (0.9, 100)])])),
        preset("Poster Art",
               (.posterize, ["levels": .number(5)]),
               (.gradientMap, [:]),
               (.stroke, ["size": .number(10)]))
    ]

    private static func preset(_ name: String, _ effects: (EffectDefinition, [String: Setting])...) -> EffectPreset {
        let side = 1080.0
        return EffectPreset(name: name, width: side, height: side, effects: effects.map { definition, settings in
            var effect = EffectInstance(definition, layerSize: CGSize(width: side, height: side))
            for (id, setting) in settings {
                assert(effect.values[id] != nil, "\(definition.id) has no \(id)")
                effect.values[id] = value(setting)
            }
            return effect
        })
    }

    private static func value(_ setting: Setting) -> EffectValue {
        switch setting {
        case .number(let number): .number(AnimatableProperty(number))
        case .settle(let keys): .number(settling(keys.map { ($0.0, $0.1) }))
        case .jump(let keys): .number(animated(keys.map { Keyframe(time: $0.0, value: $0.1, interpolation: .hold) }))
        case .slide(let keys): .point(settling(keys.map { ($0.0, Vec3(x: $0.1, y: $0.2)) }))
        case .color(let hex): .color(AnimatableProperty(RGBA(hex: hex)))
        case .on: .toggle(true)
        case .option(let index): .choice(index)
        case .curve(let points): .curve(points.map { Vec2(x: $0.0, y: $0.1) })
        }
    }

    private static func animated<Value>(_ keyframes: [Keyframe<Value>]) -> AnimatableProperty<Value> {
        var property = AnimatableProperty(keyframes[0].value)
        for keyframe in keyframes { property.insert(keyframe) }
        return property
    }

    private static func settling<Value>(_ keys: [(Double, Value)]) -> AnimatableProperty<Value> {
        animated(keys.map { time, value in
            var keyframe = Keyframe(time: time, value: value)
            keyframe.timing.setEases([TemporalEase(speed: 0, influence: 0.75)], side: .incoming)
            return keyframe
        })
    }
}
