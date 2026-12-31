extension EffectDefinition {
    static let chromaKey = EffectDefinition("chromaKey", "Chroma Key", .keying, [
        .color("screen", "Screen Color", 0x00B140),
        .percent("tolerance", "Screen Gain", 35),
        .percent("softness", "Edge Softness", 20),
        .percent("clipBlack", "Clip Black", 0),
        .percent("clipWhite", "Clip White", 100),
        .percent("despill", "Despill", 100),
        .choice("view", "View", ["Final Result", "Screen Matte", "Source"])
    ], shader: "chromaKeyEffect")
}
