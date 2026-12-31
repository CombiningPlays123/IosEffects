extension EffectDefinition {
    static let gradientWipe = EffectDefinition("gradientWipe", "Gradient Wipe", .transition, [
        .percent("completion", "Transition Completion", 0),
        .percent("softness", "Transition Softness", 10),
        .layer("gradient", "Gradient Layer"),
        .toggle("invert", "Invert Gradient")
    ]) { c in
        c.run("gradientWipeEffect", [c.input, c.layerImage("gradient") ?? c.input], c.values.packed)
    }
}
