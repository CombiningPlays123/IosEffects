extension EffectDefinition {
    static let linearWipe = EffectDefinition("linearWipe", "Linear Wipe", .transition, [
        .percent("completion", "Transition Completion", 0),
        .angle("angle", "Wipe Angle", 90),
        .number("feather", "Feather", 0, 0...2000, unit: "px")
    ], shader: "linearWipeEffect")
}
