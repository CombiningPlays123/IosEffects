extension EffectDefinition {
    static let setMatte = EffectDefinition("setMatte", "Set Matte", .utility, [
        .layer("matte", "Take Matte From"),
        .choice("channel", "Use For Matte", ["Alpha", "Luminance", "Red", "Green", "Blue"]),
        .toggle("invert", "Invert Matte")
    ]) { c in
        guard let matte = c.layerImage("matte") else { return c.input }
        return c.run("setMatteEffect", [c.input, matte], c.values.packed)
    }
}
