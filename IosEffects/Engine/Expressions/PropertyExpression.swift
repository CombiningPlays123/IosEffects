import Foundation

/// A formula that replaces a property's keyframed value.
struct PropertyExpression: Codable, Equatable, Sendable {
    var source: String
    var isEnabled = true
    /// Keeps two properties of one layer from wiggling in step.
    var seed = UInt32.random(in: .min ... .max)
}

struct ExpressionError: LocalizedError, Equatable {
    var message: String
    var errorDescription: String? { message }

    init(_ message: String) { self.message = message }
}

extension AnimatableProperty {
    /// The expression's result, or the keyframed value when there is no working expression.
    func value(at layerTime: Double, in context: ExpressionContext) -> Value {
        guard let expression, expression.isEnabled else { return value(at: layerTime) }
        return (try? result(of: expression, at: layerTime, in: context)) ?? value(at: layerTime)
    }

    func result(of expression: PropertyExpression, at layerTime: Double,
                in context: ExpressionContext) throws -> Value {
        let program = try ExpressionLibrary.shared.program(for: expression.source)
        let current = value(at: layerTime).components
        var context = context
        context.seed ^= SmoothNoise.mix(UInt64(expression.seed))
        let output = try ExpressionEvaluator(property: self, layerTime: layerTime, context: context).run(program)
        let components: [Double]
        switch output {
        case .number(let number):
            components = Array(repeating: number, count: current.count)
        case .vector(let vector):
            // [x, y] on a 3D value leaves z alone.
            components = current.indices.map { $0 < vector.count ? vector[$0] : current[$0] }
        case .text:
            throw ExpressionError("The result is text, but this property needs a number")
        }
        guard components.allSatisfy(\.isFinite) else {
            throw ExpressionError("The result isn’t a number. Check for division by zero")
        }
        return Value(components: components)
    }
}

/// Remembers parsed programs, since every frame evaluates the same few expressions.
final class ExpressionLibrary: @unchecked Sendable {
    static let shared = ExpressionLibrary()

    private let lock = NSLock()
    private var programs: [String: Result<ExpressionProgram, ExpressionError>] = [:]

    func program(for source: String) throws -> ExpressionProgram {
        lock.lock()
        defer { lock.unlock() }
        if let known = programs[source] { return try known.get() }
        let result: Result<ExpressionProgram, ExpressionError>
        do {
            result = .success(try ExpressionParser.parse(source))
        } catch {
            result = .failure(error as? ExpressionError ?? ExpressionError("This expression can’t be read"))
        }
        if programs.count > 256 { programs.removeAll() }
        programs[source] = result
        return try result.get()
    }
}
