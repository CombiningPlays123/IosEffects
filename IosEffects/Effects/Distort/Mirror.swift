extension EffectDefinition {
    static let mirror = EffectDefinition("mirror", "Mirror", .distort, [
        .point("center", "Reflection Center"),
        .angle("angle", "Reflection Angle", 90)
    ], shader: "mirrorEffect")
}
