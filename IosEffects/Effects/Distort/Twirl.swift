extension EffectDefinition {
    static let twirl = EffectDefinition("twirl", "Twirl", .distort, [
        .angle("angle", "Angle", 90),
        .percent("radius", "Twirl Radius", 50, 0...200),
        .point("center", "Twirl Center")
    ], shader: "twirlEffect")
}
