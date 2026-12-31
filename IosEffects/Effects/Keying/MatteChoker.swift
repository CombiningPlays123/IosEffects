extension EffectDefinition {
    static let matteChoker = EffectDefinition("matteChoker", "Matte Choker", .keying, [
        .number("softness1", "Geometric Softness 1", 4, 0...100, unit: "px", step: 0.1),
        .number("choke1", "Choke 1", 50, -100...100, step: 0.5),
        .percent("gray1", "Gray Level Softness 1", 10),
        .number("softness2", "Geometric Softness 2", 0, 0...100, unit: "px", step: 0.1),
        .number("choke2", "Choke 2", 0, -100...100, step: 0.5),
        .percent("gray2", "Gray Level Softness 2", 100)
    ], padding: { $0.number("softness1") + $0.number("softness2") }) { c in
        var image = c.input
        // The first round closes holes, the second one trims the edge.
        for round in 1...2 where c.number("softness\(round)") > 0 {
            let soft = c.blur(image, radius: c.number("softness\(round)"))
            image = c.run("matteChokerEffect", [image, soft],
                          c.number("choke\(round)") / 100, c.number("gray\(round)") / 100)
        }
        return image
    }
}
