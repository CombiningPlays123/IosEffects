import Foundation
import simd

/// The pieces of text a selector counts.
struct TextUnits {
    /// The piece each character belongs to. `nil` leaves the character out.
    var indices: [Int?]
    var count: Int

    init(_ layout: TextLayout, basis: TextSelector.Basis) {
        let characters = layout.characters
        switch basis {
        case .characters:
            indices = Array(characters.indices)
        case .charactersWithoutSpaces:
            var next = 0
            indices = characters.map { character in
                guard !character.isSpace else { return nil }
                defer { next += 1 }
                return next
            }
        case .words:
            indices = characters.map(\.word)
        case .lines:
            indices = characters.map(\.line)
        }
        count = (indices.compactMap { $0 }.max() ?? -1) + 1
    }
}

/// How much of an animator lands on each piece of text, from 0 to 1 before `amount`.
struct RangeSelection {
    /// Fractions of the text, offset included.
    var start: Double
    var end: Double
    var shape = TextSelector.Shape.square
    var smoothness = 1.0
    /// -1...1. Positive values linger near full or near no effect; negative ones hurry away from it.
    var easeHigh = 0.0
    var easeLow = 0.0

    func value(unit: Int, of count: Int) -> Double {
        guard count > 0 else { return 0 }
        let low = min(start, end), high = max(start, end)
        let left = Double(unit) / Double(count), right = Double(unit + 1) / Double(count)
        let center = (left + right) / 2
        let width = high - low
        let progress = width > 1e-9 ? (center - low) / width : (center < low ? 0 : 1)
        let isInside = width > 1e-9 && progress > 0 && progress < 1

        let value: Double
        switch shape {
        case .square:
            let covered = ((min(right, high) - max(left, low)) * Double(count)).clamped(to: 0...1)
            // Less smoothness makes each piece switch over faster.
            value = smoothness < 0.001 ? (covered >= 0.5 ? 1 : 0)
                : ((covered - 0.5) / smoothness + 0.5).clamped(to: 0...1)
        case .rampUp: value = progress.clamped(to: 0...1)
        case .rampDown: value = 1 - progress.clamped(to: 0...1)
        case .triangle: value = isInside ? 1 - abs(2 * progress - 1) : 0
        case .round: value = isInside ? (1 - pow(2 * progress - 1, 2)).squareRoot() : 0
        case .smooth: value = isInside ? 0.5 - 0.5 * cos(2 * .pi * progress) : 0
        }
        return eased(value)
    }

    private func eased(_ value: Double) -> Double {
        guard value > 0, value < 1, easeHigh != 0 || easeLow != 0 else { return value }
        let u = CubicBezier.solve(x: value, x1: max(easeLow, 0), x2: 1 - max(easeHigh, 0))
        return CubicBezier.evaluate(0, max(-easeLow, 0), 1 - max(-easeHigh, 0), 1, at: u)
    }

    /// A repeatable shuffle of `0..<count`.
    static func shuffledOrder(count: Int, seed: UInt64) -> [Int] {
        var order = Array(0..<count)
        var state = SmoothNoise.mix(seed)
        for index in stride(from: count - 1, to: 0, by: -1) {
            state = SmoothNoise.mix(state)
            order.swapAt(index, Int(state % UInt64(index + 1)))
        }
        return order
    }
}

/// Smooth random amounts that differ between neighbors and change over time.
struct WigglySelection {
    var minimum: Double
    var maximum: Double
    /// Wiggles so far.
    var phase: Double
    /// 0: every piece moves alone. 1: all move as one.
    var correlation: Double
    var spacePhase = 0.0
    var isLocked = false
    var seed: UInt64

    /// One amount each for x, y and z.
    func value(unit: Int) -> SIMD3<Double> {
        let place = Double(unit) * (1 - correlation) + spacePhase
        let cell = place.rounded(.down)
        let fraction = place - cell
        let blend = fraction * fraction * (3 - 2 * fraction)
        func noise(_ axis: UInt64) -> Double {
            func at(_ cell: Double) -> Double {
                let key = UInt64(bitPattern: Int64(cell)) &* 4 &+ axis
                return SmoothNoise.value(at: phase, seed: SmoothNoise.mix(seed ^ SmoothNoise.mix(key)))
            }
            let mixed = at(cell) + (at(cell + 1) - at(cell)) * blend
            return minimum + (maximum - minimum) * (mixed + 1) / 2
        }
        let x = noise(0)
        return isLocked ? SIMD3(repeating: x) : SIMD3(x, noise(1), noise(2))
    }
}

extension TextSelector.Mode {
    /// What a selector at the top of the list combines with.
    var startingAmount: Double {
        switch self {
        case .add, .max, .difference: 0
        case .subtract, .intersect, .min: 1
        }
    }

    func combine(_ total: SIMD3<Double>, _ value: SIMD3<Double>) -> SIMD3<Double> {
        let result = switch self {
        case .add: total + value
        case .subtract: total - value
        case .intersect: total * value
        case .min: simd_min(total, value)
        case .max: simd_max(total, value)
        case .difference: simd_abs(total - value)
        }
        return simd_clamp(result, SIMD3(repeating: -1), SIMD3(repeating: 1))
    }
}

extension TextAnimator {
    /// How much of this animator each character gets, for x, y and z.
    func amounts(for layout: TextLayout, layer: Layer, geometry: LayerGeometry, number: Int) -> [SIMD3<Double>] {
        let count = layout.characters.count
        guard let first = selectors.first else { return Array(repeating: SIMD3(repeating: 1), count: count) }
        let start = (TextSelector.Mode(rawValue: first.choice("mode")) ?? .add).startingAmount
        var totals = Array(repeating: SIMD3(repeating: start), count: count)
        for (index, selector) in selectors.enumerated() {
            let values = EffectValues(selector, layer: layer, geometry: geometry)
            let units = TextUnits(layout, basis: TextSelector.Basis(rawValue: values.choice("basis")) ?? .characters)
            let mode = TextSelector.Mode(rawValue: values.choice("mode")) ?? .add
            // Two selectors with the same seed still shouldn't move in step.
            let seed = SmoothNoise.mix(UInt64(values.number("seed"))) ^ UInt64(number * 64 + index)
            let perUnit = selector.amounts(values, count: units.count, seed: seed,
                                           time: layer.layerTime(at: geometry.time))
            for character in 0..<count {
                let value = units.indices[character].map { perUnit[$0] } ?? .zero
                totals[character] = mode.combine(totals[character], value)
            }
        }
        return totals
    }
}

private extension TextSelector {
    func amounts(_ values: EffectValues, count: Int, seed: UInt64, time: Double) -> [SIMD3<Double>] {
        switch kind {
        case .range:
            let whole = values.choice("units") == 1 ? Double(max(count, 1)) : 100
            let offset = values.number("offset")
            let range = RangeSelection(
                start: (values.number("start") + offset) / whole, end: (values.number("end") + offset) / whole,
                shape: Shape(rawValue: values.choice("shape")) ?? .square,
                smoothness: values.number("smoothness") / 100,
                easeHigh: values.number("easeHigh") / 100, easeLow: values.number("easeLow") / 100)
            let order = values.isOn("randomize") ? RangeSelection.shuffledOrder(count: count, seed: seed)
                : Array(0..<count)
            let amount = values.number("amount") / 100
            return order.map { SIMD3(repeating: range.value(unit: $0, of: count) * amount) }
        case .wiggly:
            let wiggle = WigglySelection(
                minimum: values.number("minimum") / 100, maximum: values.number("maximum") / 100,
                phase: time * values.number("speed") + values.number("timePhase") / 360,
                correlation: values.number("correlation") / 100, spacePhase: values.number("spacePhase") / 360,
                isLocked: values.isOn("lock"), seed: seed)
            return (0..<count).map { wiggle.value(unit: $0) }
        }
    }
}
