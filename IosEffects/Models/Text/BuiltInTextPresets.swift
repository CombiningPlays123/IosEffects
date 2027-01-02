import Foundation

/// The text animations that ship with the app.
enum BuiltInTextPresets {
    private enum Setting {
        case number(Double)
        case vector(Double, Double, Double)
        /// Seconds and values, at a steady pace.
        case keys([(Double, Double)])
        /// Seconds and values. Starts fast and settles gently.
        case settle([(Double, Double)])
        /// Seconds and values, over and over.
        case loop([(Double, Double)])
        case color(UInt32)
        case on
        case basis(TextSelector.Basis)
        case shape(TextSelector.Shape)
    }

    static let all: [TextPreset] = entrances + loops + exits

    private static let entrances: [TextPreset] = [
        TextPreset(name: "Typewriter", note: "Letters appear one by one", group: .entrance, animators: [
            animator("Typewriter", ["opacity": .number(0)],
                     range(["start": .keys([(0, 0), (1.8, 100)]), "smoothness": .number(0)]))
        ]),
        TextPreset(name: "Soft Fade", note: "A gentle fade from left to right", group: .entrance, animators: [
            animator("Soft Fade", ["opacity": .number(0)], sweepIn(60, 1.4))
        ]),
        TextPreset(name: "Rise Up", note: "Letters float up into place", group: .entrance, animators: [
            animator("Rise Up", ["position": .vector(0, 90, 0), "opacity": .number(0)], sweepIn(50, 1.2))
        ]),
        TextPreset(name: "Drop In", note: "Letters fall from above", group: .entrance, animators: [
            animator("Drop In", ["position": .vector(0, -160, 0), "rotation": .number(-12), "opacity": .number(0)],
                     sweepIn(40, 1.2))
        ]),
        TextPreset(name: "Slide In", note: "Letters glide in from the right", group: .entrance, animators: [
            animator("Slide In", ["position": .vector(260, 0, 0), "opacity": .number(0)], sweepIn(50, 1.1))
        ]),
        TextPreset(name: "Pop In", note: "Letters burst to full size with a bounce", group: .entrance, animators: [
            animator("Pop In", ["scale": .vector(0, 0, 100)], range([
                "end": .number(25), "offset": .keys([(0, -25), (1.1, 120)]), "shape": .shape(.rampUp)
            ])),
            animator("Bounce", ["scale": .vector(145, 145, 100)], range([
                "start": .number(-19), "end": .number(3), "offset": .keys([(0, -25), (1.1, 120)]),
                "shape": .shape(.smooth)
            ]))
        ]),
        TextPreset(name: "Spin In", note: "Letters whirl as they grow", group: .entrance, animators: [
            animator("Spin In", ["rotation": .number(-200), "scale": .vector(0, 0, 100), "opacity": .number(0)],
                     sweepIn(50, 1.3))
        ]),
        TextPreset(name: "Focus In", note: "Letters sharpen out of a blur", group: .entrance, animators: [
            animator("Focus In", ["blur": .number(45), "opacity": .number(0)], sweepIn(70, 1.3))
        ]),
        TextPreset(name: "Zoom Through", note: "Huge letters land one after another", group: .entrance, animators: [
            animator("Zoom Through", ["scale": .vector(450, 450, 100), "blur": .number(12), "opacity": .number(0)],
                     sweepIn(40, 1.2))
        ]),
        TextPreset(name: "Gather", note: "Scattered letters find their places", group: .entrance, animators: [
            animator("Gather", ["position": .vector(380, 420, 0), "rotation": .number(160), "opacity": .number(0)],
                     sweepIn(100, 1.6), wiggle(["speed": .number(0), "correlation": .number(0)])),
            animator("Fade", ["opacity": .number(0)], sweepIn(100, 1.1))
        ]),
        TextPreset(name: "Random Fade", note: "Letters fade in, in no particular order", group: .entrance, animators: [
            animator("Random Fade", ["opacity": .number(0)], sweepIn(40, 1.4, ["randomize": .on, "seed": .number(3)]))
        ]),
        TextPreset(name: "Word by Word", note: "Whole words step up in turn", group: .entrance, animators: [
            animator("Word by Word", ["position": .vector(0, 50, 0), "scale": .vector(80, 80, 100), "opacity": .number(0)],
                     sweepIn(30, 1.6, ["basis": .basis(.words)]))
        ], pivot: .word),
        TextPreset(name: "Line by Line", note: "Each line slides in after the last", group: .entrance, animators: [
            animator("Line by Line", ["position": .vector(-300, 0, 0), "opacity": .number(0)],
                     sweepIn(50, 1.6, ["basis": .basis(.lines)]))
        ], pivot: .line),
        TextPreset(name: "Close Up", note: "Wide spacing tightens as the text appears", group: .entrance, animators: [
            animator("Close Up", ["tracking": .settle([(0, 900), (1.6, 0)]), "blur": .settle([(0, 10), (1, 0)]),
                                  "opacity": .settle([(0, 0), (1, 100)])])
        ]),
        TextPreset(name: "Static Burst", note: "Letters jump about before they lock in", group: .entrance, animators: [
            animator("Static Burst", ["position": .vector(120, 40, 0), "skew": .number(40)],
                     range(["start": .keys([(0, 0), (1, 100)]), "randomize": .on, "smoothness": .number(0)]),
                     wiggle(["speed": .number(18), "correlation": .number(0)])),
            animator("Reveal", ["opacity": .number(0)],
                     range(["start": .keys([(0, 0), (0.7, 100)]), "randomize": .on, "smoothness": .number(0),
                            "seed": .number(8)]))
        ]),
        TextPreset(name: "Flip Up", note: "Letters swing up from flat in 3D", group: .entrance, animators: [
            animator("Flip Up", ["rotationX": .number(-100), "opacity": .number(0)], sweepIn(45, 1.3))
        ], isPerCharacter3D: true),
        TextPreset(name: "Revolving Door", note: "Letters turn to face you in 3D", group: .entrance, animators: [
            animator("Revolving Door", ["rotationY": .number(110), "opacity": .number(0)], sweepIn(45, 1.3))
        ], isPerCharacter3D: true),
        TextPreset(name: "From the Deep", note: "Letters fly in from far away in 3D", group: .entrance, animators: [
            animator("From the Deep", ["position": .vector(0, 200, 4000), "opacity": .number(0)], sweepIn(60, 1.5))
        ], isPerCharacter3D: true),
        TextPreset(name: "Tumble", note: "Letters roll in past the camera in 3D", group: .entrance, animators: [
            animator("Tumble", ["position": .vector(0, -250, -500), "rotationX": .number(150),
                                "rotationY": .number(-90), "rotation": .number(60), "opacity": .number(0)],
                     sweepIn(60, 1.6))
        ], isPerCharacter3D: true)
    ]

    private static let loops: [TextPreset] = [
        TextPreset(name: "Wave", note: "A ripple runs along the text", group: .loop, animators: [
            animator("Wave", ["position": .vector(0, -45, 0)], wave(50, 1.6))
        ]),
        TextPreset(name: "Pulse Run", note: "Letters swell in turn", group: .loop, animators: [
            animator("Pulse Run", ["scale": .vector(140, 140, 100)], wave(35, 1.8))
        ]),
        TextPreset(name: "Color Sweep", note: "A band of color passes through", group: .loop, animators: [
            animator("Color Sweep", ["fillColor": .color(0xFF9F1C)], wave(60, 1.8))
        ]),
        TextPreset(name: "Jitter", note: "Nervous, hand-drawn shaking", group: .loop, animators: [
            animator("Jitter", ["position": .vector(5, 7, 0), "rotation": .number(6)],
                     wiggle(["speed": .number(9), "correlation": .number(0)]))
        ]),
        TextPreset(name: "Drift", note: "Letters bob as if on water", group: .loop, animators: [
            animator("Drift", ["position": .vector(6, 18, 0), "rotation": .number(7)],
                     wiggle(["speed": .number(0.6), "correlation": .number(60)]))
        ]),
        TextPreset(name: "Bad Neon", note: "Letters flicker like a failing sign", group: .loop, animators: [
            animator("Bad Neon", ["opacity": .number(0)],
                     wiggle(["speed": .number(11), "correlation": .number(0), "minimum": .number(-100),
                             "maximum": .number(75)]))
        ]),
        TextPreset(name: "Turntable", note: "Letters spin around in turn in 3D", group: .loop, animators: [
            animator("Turntable", ["rotationY": .number(360)],
                     range(["end": .number(40), "offset": .loop([(0, -40), (2.2, 100)]), "shape": .shape(.rampDown),
                            "easeHigh": .number(40), "easeLow": .number(40)]))
        ], isPerCharacter3D: true)
    ]

    private static let exits: [TextPreset] = [
        TextPreset(name: "Fade Away", note: "A gentle fade from left to right", group: .exit, animators: [
            animator("Fade Away", ["opacity": .number(0)], sweepOut(60, 1.2))
        ]),
        TextPreset(name: "Lift Off", note: "Letters rise and disappear", group: .exit, animators: [
            animator("Lift Off", ["position": .vector(0, -140, 0), "opacity": .number(0)], sweepOut(50, 1.1))
        ]),
        TextPreset(name: "Crumble", note: "Letters drop off at random", group: .exit, animators: [
            animator("Crumble", ["position": .vector(0, 420, 0), "rotation": .number(75), "opacity": .number(0)],
                     sweepOut(50, 1.4, ["randomize": .on, "seed": .number(5)]))
        ]),
        TextPreset(name: "Dissolve", note: "Letters blur into nothing", group: .exit, animators: [
            animator("Dissolve", ["blur": .number(45), "opacity": .number(0)], sweepOut(70, 1.2))
        ]),
        TextPreset(name: "Blast", note: "Letters fly apart", group: .exit, animators: [
            animator("Blast", ["position": .vector(900, 900, 0), "rotation": .number(240)], sweepOut(100, 1.2),
                     wiggle(["speed": .number(0), "correlation": .number(0)])),
            animator("Fade", ["opacity": .number(0)], sweepOut(100, 1.2))
        ]),
        TextPreset(name: "Shrink Away", note: "Letters collapse in turn", group: .exit, animators: [
            animator("Shrink Away", ["scale": .vector(0, 0, 100), "opacity": .number(0)], sweepOut(40, 1))
        ])
    ]

    // MARK: Building blocks

    /// Everything starts changed, then returns to normal from left to right. `width` is how much of the text is
    /// on the move at once, in percent.
    private static func sweepIn(_ width: Double, _ duration: Double, _ extra: [String: Setting] = [:]) -> TextSelector {
        range(["end": .number(width), "offset": .keys([(0, -width), (duration, 100)]), "shape": .shape(.rampUp),
               "easeLow": .number(70)].merging(extra) { $1 })
    }

    /// Everything starts normal, then changes from left to right.
    private static func sweepOut(_ width: Double, _ duration: Double, _ extra: [String: Setting] = [:]) -> TextSelector {
        range(["end": .number(width), "offset": .keys([(0, -width), (duration, 100)]), "shape": .shape(.rampDown),
               "easeLow": .number(70)].merging(extra) { $1 })
    }

    private static func wave(_ width: Double, _ duration: Double) -> TextSelector {
        range(["end": .number(width), "offset": .loop([(0, -width), (duration, 100)]), "shape": .shape(.smooth)])
    }

    private static func animator(_ name: String, _ settings: [String: Setting],
                                 _ selectors: TextSelector...) -> TextAnimator {
        for id in settings.keys {
            assert(TextAnimator.properties.contains { $0.id == id }, "Animators have no \(id)")
        }
        return TextAnimator(name: name, values: settings.mapValues(value), selectors: selectors)
    }

    private static func range(_ settings: [String: Setting]) -> TextSelector { selector(.range, settings) }
    private static func wiggle(_ settings: [String: Setting]) -> TextSelector { selector(.wiggly, settings) }

    private static func selector(_ kind: TextSelector.Kind, _ settings: [String: Setting]) -> TextSelector {
        let selector = TextSelector(kind: kind, values: settings.mapValues(value))
        for id in settings.keys { assert(selector.parameters.contains { $0.id == id }, "\(kind) has no \(id)") }
        return selector
    }

    private static func value(_ setting: Setting) -> EffectValue {
        switch setting {
        case .number(let number): return .number(AnimatableProperty(number))
        case .vector(let x, let y, let z): return .point(AnimatableProperty(Vec3(x: x, y: y, z: z)))
        case .keys(let keys): return .number(steady(keys))
        case .settle(let keys): return .number(BuiltInPresets.settling(keys.map { ($0.0, $0.1) }))
        case .loop(let keys):
            var property = steady(keys)
            property.expression = PropertyExpression(source: "loopOut(\"cycle\")", seed: 0)
            return .number(property)
        case .color(let hex): return .color(AnimatableProperty(RGBA(hex: hex)))
        case .on: return .toggle(true)
        case .basis(let basis): return .choice(basis.rawValue)
        case .shape(let shape): return .choice(shape.rawValue)
        }
    }

    private static func steady(_ keys: [(Double, Double)]) -> AnimatableProperty<Double> {
        BuiltInPresets.animated(keys.map { Keyframe(time: $0.0, value: $0.1) })
    }
}
