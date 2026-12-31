extension EffectDefinition {
    static let posterizeTime = EffectDefinition("posterizeTime", "Posterize Time", .motion, [
        .number("rate", "Frame Rate", 12, 0.1...120, unit: "fps", step: 0.1)
    ], note: innerMotionNote) { c in
        // Rounding keeps a frame that starts exactly on a step from falling back to the one before.
        let step = (c.time * c.number("rate") + 1e-4).rounded(.down)
        let offset = step / c.number("rate") - c.time
        return abs(offset) < 1e-3 ? c.input : c.image(atOffset: offset) ?? c.input
    }
}
