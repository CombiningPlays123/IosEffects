extension EffectDefinition {
    static let venetianBlinds = EffectDefinition("venetianBlinds", "Venetian Blinds", .transition, [
        .percent("completion", "Transition Completion", 0),
        .angle("direction", "Direction"),
        .number("width", "Width", 60, 1...4000, unit: "px"),
        .number("feather", "Feather", 0, 0...2000, unit: "px")
    ], shader: "venetianBlindsEffect")
}
