extension EffectDefinition {
    static let personMatte = EffectDefinition("personMatte", "Person Cutout", .keying, [
        .choice("keep", "Keep", ["Person", "Background"]),
        .choice("quality", "Quality", ["Fast", "Balanced", "Accurate"], 1),
        .percent("edge", "Edge Position", 50, 2...98),
        .percent("softness", "Edge Softness", 30),
        .number("feather", "Feather", 0, 0...500, unit: "px", step: 0.25),
        .toggle("showsMatte", "Show Matte", false)
    ], note: "For imported videos and pictures. Finds people on the device; nothing is uploaded.") { c in
        let quality = FootageStore.PersonQuality(rawValue: c.values.choice("quality")) ?? .balanced
        // Without a result the picture stays whole, which is easier to notice than a missing layer.
        guard let person = c.personImage(quality) else { return c.input }
        var matte = c.run("personMatteEffect", [person], c.number("edge") / 100, c.number("softness") / 100,
                          Double(c.values.choice("keep")))
        matte = c.blur(matte, radius: c.number("feather"))
        return c.run("personCutEffect", [c.input, matte], c.values.isOn("showsMatte") ? 1 : 0)
    }
}
