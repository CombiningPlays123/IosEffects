extension EffectDefinition {
    static let radialWipe = EffectDefinition("radialWipe", "Radial Wipe", .transition, [
        .percent("completion", "Transition Completion", 0),
        .angle("start", "Start Angle"),
        .point("center", "Wipe Center"),
        .choice("direction", "Wipe", ["Clockwise", "Counterclockwise", "Both"]),
        .number("feather", "Feather", 0, 0...2000, unit: "px")
    ], shader: "radialWipeEffect")
}
