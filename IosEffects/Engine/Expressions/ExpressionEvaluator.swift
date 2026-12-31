import Foundation

enum ExpressionValue: Equatable {
    case number(Double)
    case vector([Double])
    case text(String)
}

/// What an expression can see besides its own property.
struct ExpressionContext {
    /// Composition seconds.
    var time: Double
    /// The layer's number in the timeline, counting from 1 at the top.
    var index: Int
    /// Keeps each layer's random motion different.
    var seed: UInt64
}

/// Runs a parsed program. It can only do arithmetic and read its own property, so nothing it does reaches
/// files, the network or the rest of the app.
struct ExpressionEvaluator {
    let property: any KeyframedProperty
    let layerTime: Double
    let context: ExpressionContext

    func run(_ program: ExpressionProgram) throws -> ExpressionValue {
        var variables: [String: ExpressionValue] = [:]
        var result = ExpressionValue.number(0)
        for statement in program.statements {
            result = try evaluate(statement.node, variables)
            if let name = statement.name { variables[name] = result }
        }
        return result
    }

    private func evaluate(_ node: ExpressionNode, _ variables: [String: ExpressionValue]) throws -> ExpressionValue {
        switch node {
        case .number(let number):
            return .number(number)
        case .text(let text):
            return .text(text)
        case .array(let items):
            return .vector(try items.map { try number(evaluate($0, variables)) })
        case .variable(let name):
            if let known = variables[name] { return known }
            return try builtIn(name)
        case .unary(let symbol, let operand):
            let value = try evaluate(operand, variables)
            if symbol == "!" { return .number(try number(value) == 0 ? 1 : 0) }
            return try combine(value, .number(-1), *)
        case .conditional(let condition, let whenTrue, let whenFalse):
            return try evaluate(try number(evaluate(condition, variables)) != 0 ? whenTrue : whenFalse, variables)
        case .index(let list, let position):
            guard case .vector(let vector) = try evaluate(list, variables) else {
                throw ExpressionError("Only lists such as value can use [ ]")
            }
            guard let index = Int(exactly: try number(evaluate(position, variables))), vector.indices.contains(index)
            else { throw ExpressionError("[ ] must be between 0 and \(vector.count - 1)") }
            return .number(vector[index])
        case .call(let name, let arguments):
            return try call(name, try arguments.map { try evaluate($0, variables) })
        case .binary(let symbol, let left, let right):
            return try binary(symbol, evaluate(left, variables), evaluate(right, variables))
        }
    }

    private func builtIn(_ name: String) throws -> ExpressionValue {
        switch name {
        case "time": return .number(context.time)
        case "index": return .number(Double(context.index))
        case "value": return wrap(property.components(at: layerTime))
        case "PI": return .number(.pi)
        case "true": return .number(1)
        case "false": return .number(0)
        default: throw ExpressionError("“\(name)” isn’t available")
        }
    }

    // MARK: Arithmetic

    private func binary(_ symbol: String, _ a: ExpressionValue, _ b: ExpressionValue) throws -> ExpressionValue {
        func test(_ result: Bool) -> ExpressionValue { .number(result ? 1 : 0) }
        switch symbol {
        case "+": return try combine(a, b, +)
        case "-": return try combine(a, b, -)
        case "*": return try combine(a, b, *)
        case "/": return try combine(a, b, /)
        case "%": return try combine(a, b) { $0.truncatingRemainder(dividingBy: $1) }
        case "==": return test(a == b)
        case "!=": return test(a != b)
        case "<": return test(try number(a) < number(b))
        case ">": return test(try number(a) > number(b))
        case "<=": return test(try number(a) <= number(b))
        case ">=": return test(try number(a) >= number(b))
        case "&&": return test(try number(a) != 0 && number(b) != 0)
        case "||": return test(try number(a) != 0 || number(b) != 0)
        default: throw ExpressionError("“\(symbol)” isn’t available")
        }
    }

    /// A number combines with every entry of a list; two lists combine entry by entry.
    private func combine(_ a: ExpressionValue, _ b: ExpressionValue,
                         _ operation: (Double, Double) -> Double) throws -> ExpressionValue {
        switch (a, b) {
        case (.number(let a), .number(let b)):
            return .number(operation(a, b))
        case (.vector(let a), .number(let b)):
            return .vector(a.map { operation($0, b) })
        case (.number(let a), .vector(let b)):
            return .vector(b.map { operation(a, $0) })
        case (.vector(let a), .vector(let b)):
            // [x, y] works with a 3D value: the missing entries count as zero.
            return .vector((0..<max(a.count, b.count)).map {
                operation($0 < a.count ? a[$0] : 0, $0 < b.count ? b[$0] : 0)
            })
        case (.text, _), (_, .text):
            throw ExpressionError("Text can’t be used in math")
        }
    }

    private func number(_ value: ExpressionValue) throws -> Double {
        guard case .number(let number) = value else { throw ExpressionError("A single number is needed here") }
        return number
    }

    private func wrap(_ components: [Double]) -> ExpressionValue {
        components.count == 1 ? .number(components[0]) : .vector(components)
    }

    // MARK: Functions

    private func call(_ name: String, _ arguments: [ExpressionValue]) throws -> ExpressionValue {
        func need(_ range: ClosedRange<Int>) throws {
            guard range.contains(arguments.count) else {
                let count = range.count == 1 ? "\(range.lowerBound)" : "\(range.lowerBound) to \(range.upperBound)"
                throw ExpressionError("\(name)( ) needs \(count) value\(range == 1...1 ? "" : "s")")
            }
        }
        func argument(_ index: Int, default fallback: Double = 0) throws -> Double {
            index < arguments.count ? try number(arguments[index]) : fallback
        }

        if let function = Self.functions[name] {
            try need(1...1)
            return .number(function(try argument(0)))
        }
        switch name {
        case "wiggle":
            try need(2...4)
            return wiggle(frequency: try argument(0), amplitude: try argument(1),
                          octaves: try argument(2, default: 1), falloff: try argument(3, default: 0.5))
        case "loopOut", "loopIn":
            try need(0...1)
            guard case .text(let kind) = arguments.first ?? .text("cycle") else {
                throw ExpressionError("\(name)( ) needs a type in quotes, like \"cycle\"")
            }
            return try loop(kind, isOut: name == "loopOut")
        case "min", "max":
            try need(2...16)
            let numbers = try arguments.map(number)
            return .number(numbers.dropFirst().reduce(numbers[0]) { name == "min" ? min($0, $1) : max($0, $1) })
        case "pow":
            try need(2...2)
            return .number(pow(try argument(0), try argument(1)))
        case "atan2":
            try need(2...2)
            return .number(atan2(try argument(0), try argument(1)))
        case "clamp":
            try need(3...3)
            let (low, high) = (try argument(1), try argument(2))
            return .number(max(min(low, high), min(max(low, high), try argument(0))))
        case "linear", "ease":
            // linear(t, tMin, tMax, valueAtMin, valueAtMax)
            try need(5...5)
            let (start, end) = (try argument(1), try argument(2))
            var progress = end == start ? 1 : ((try argument(0) - start) / (end - start)).clamped(to: 0...1)
            if name == "ease" { progress = progress * progress * (3 - 2 * progress) }
            let change = try combine(arguments[4], arguments[3], -)
            return try combine(arguments[3], try combine(change, .number(progress), *), +)
        default:
            throw ExpressionError("“\(name)( )” isn’t available")
        }
    }

    private static let functions: [String: @Sendable (Double) -> Double] = [
        "sin": { sin($0) }, "cos": { cos($0) }, "tan": { tan($0) }, "asin": { asin($0) }, "acos": { acos($0) },
        "atan": { atan($0) }, "abs": { abs($0) }, "sqrt": { sqrt($0) }, "exp": { exp($0) }, "log": { log($0) },
        "floor": { floor($0) }, "ceil": { ceil($0) }, "round": { ($0 + 0.5).rounded(.down) },
        "degreesToRadians": { $0 * .pi / 180 }, "radiansToDegrees": { $0 * 180 / .pi }
    ]

    /// Smooth random movement around the current value, up to `amplitude` away.
    private func wiggle(frequency: Double, amplitude: Double, octaves: Double, falloff: Double) -> ExpressionValue {
        let count = octaves.isFinite ? Int(octaves.clamped(to: 1...8)) : 1
        return wrap(property.components(at: layerTime).enumerated().map { component, value in
            var strength = amplitude
            var speed = frequency
            return (0..<count).reduce(value) { sum, octave in
                defer {
                    strength *= falloff
                    speed *= 2
                }
                let seed = context.seed &+ UInt64(component * 8 + octave)
                return sum + strength * SmoothNoise.value(at: context.time * speed, seed: seed)
            }
        })
    }

    /// Repeats the keyframed animation after its last keyframe (`loopOut`) or before its first (`loopIn`).
    private func loop(_ kind: String, isOut: Bool) throws -> ExpressionValue {
        let keyframes = property.summaries
        guard let first = keyframes.first, let last = keyframes.last, last.time > first.time else {
            return wrap(property.components(at: layerTime))
        }
        guard ["cycle", "pingpong", "offset", "continue"].contains(kind) else {
            throw ExpressionError("Use \"cycle\", \"pingpong\", \"offset\" or \"continue\"")
        }
        let isOutside = isOut ? layerTime > last.time : layerTime < first.time
        guard isOutside else { return wrap(property.components(at: layerTime)) }

        if kind == "continue" {
            // Extend the straight line that the animation was following as it reached the end.
            let edge = isOut ? last.time : first.time
            let step = (last.time - first.time) * 1e-4
            let atEdge = property.components(at: edge)
            let inside = property.components(at: isOut ? edge - step : edge + step)
            let elapsed = isOut ? layerTime - edge : edge - layerTime
            return wrap(zip(atEdge, inside).map { $0 + ($0 - $1) / step * elapsed })
        }

        let duration = last.time - first.time
        let cycles = ((layerTime - first.time) / duration).rounded(.down)
        var phase = layerTime - first.time - cycles * duration
        if kind == "pingpong", abs(cycles.truncatingRemainder(dividingBy: 2)) == 1 { phase = duration - phase }
        let looped = property.components(at: first.time + phase)
        guard kind == "offset" else { return wrap(looped) }
        return wrap(looped.indices.map { looped[$0] + cycles * (last.values[$0] - first.values[$0]) })
    }
}
