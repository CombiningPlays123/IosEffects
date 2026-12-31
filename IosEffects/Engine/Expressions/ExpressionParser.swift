import Foundation

indirect enum ExpressionNode: Equatable, Sendable {
    case number(Double)
    case text(String)
    case array([ExpressionNode])
    case variable(String)
    case unary(String, ExpressionNode)
    case binary(String, ExpressionNode, ExpressionNode)
    case conditional(ExpressionNode, ExpressionNode, ExpressionNode)
    case call(String, [ExpressionNode])
    case index(ExpressionNode, ExpressionNode)
}

/// Statements run in order; the last one's value is the result. There are no loops or function definitions,
/// so every program finishes.
struct ExpressionProgram: Equatable, Sendable {
    struct Statement: Equatable, Sendable {
        /// The variable to assign, if any.
        var name: String?
        var node: ExpressionNode
    }

    var statements: [Statement]
}

struct ExpressionParser {
    private static let maxLength = 4000
    private static let maxDepth = 64
    /// Loosest first.
    private static let precedence: [Set<String>] = [
        ["||"], ["&&"], ["==", "!="], ["<", ">", "<=", ">="], ["+", "-"], ["*", "/", "%"]
    ]

    private let tokens: [ExpressionToken]
    private var position = 0
    private var depth = 0

    static func parse(_ source: String) throws -> ExpressionProgram {
        guard source.count <= maxLength else { throw ExpressionError("This expression is too long") }
        var parser = ExpressionParser(tokens: try ExpressionLexer.tokens(in: source))
        return try parser.program()
    }

    private init(tokens: [ExpressionToken]) { self.tokens = tokens }

    private var current: ExpressionToken? { tokens.indices.contains(position) ? tokens[position] : nil }

    private mutating func program() throws -> ExpressionProgram {
        var statements: [ExpressionProgram.Statement] = []
        while true {
            skipSeparators()
            guard current != nil else { break }
            statements.append(try statement())
            if let extra = current, extra != .separator { throw unexpected(extra) }
        }
        guard !statements.isEmpty else { throw ExpressionError("Type an expression") }
        return ExpressionProgram(statements: statements)
    }

    private mutating func statement() throws -> ExpressionProgram.Statement {
        var isDeclaration = false
        if case .name(let keyword) = current, ["var", "let", "const"].contains(keyword) {
            position += 1
            isDeclaration = true
        }
        if case .name(let name) = current, tokens.indices.contains(position + 1), tokens[position + 1] == .symbol("=") {
            position += 2
            skipSeparators()
            return .init(name: name, node: try expression())
        }
        if isDeclaration { throw ExpressionError("A variable needs a name and a value, like: let x = 5") }
        return .init(name: nil, node: try expression())
    }

    private mutating func expression() throws -> ExpressionNode {
        // Nesting is limited so that a pasted wall of brackets can't exhaust the stack.
        depth += 1
        defer { depth -= 1 }
        guard depth <= Self.maxDepth else { throw ExpressionError("This expression is nested too deeply") }

        let condition = try binary(level: 0)
        guard take("?") else { return condition }
        let whenTrue = try expression()
        try expect(":")
        return .conditional(condition, whenTrue, try expression())
    }

    private mutating func binary(level: Int) throws -> ExpressionNode {
        guard level < Self.precedence.count else { return try unary() }
        var left = try binary(level: level + 1)
        while case .symbol(let symbol) = current, Self.precedence[level].contains(symbol) {
            position += 1
            skipSeparators()
            left = .binary(symbol, left, try binary(level: level + 1))
        }
        return left
    }

    private mutating func unary() throws -> ExpressionNode {
        var symbols: [String] = []
        while case .symbol(let symbol) = current, ["-", "+", "!"].contains(symbol) {
            symbols.append(symbol)
            position += 1
            guard symbols.count <= Self.maxDepth else { throw ExpressionError("This expression is nested too deeply") }
        }
        return symbols.reversed().reduce(try postfix()) { $1 == "+" ? $0 : .unary($1, $0) }
    }

    private mutating func postfix() throws -> ExpressionNode {
        var node = try primary()
        var count = 0
        while take("[") {
            count += 1
            guard count <= Self.maxDepth else { throw ExpressionError("This expression is nested too deeply") }
            node = .index(node, try expression())
            try expect("]")
        }
        return node
    }

    private mutating func primary() throws -> ExpressionNode {
        guard let token = current else { throw ExpressionError("The expression ends too soon") }
        position += 1
        switch token {
        case .number(let number):
            return .number(number)
        case .text(let text):
            return .text(text)
        case .name(var name):
            while take(".") {
                guard case .name(let member) = current else { throw ExpressionError("Something is missing after “\(name).”") }
                position += 1
                name += "." + member
            }
            if name.hasPrefix("Math.") { name.removeFirst(5) }
            return take("(") ? .call(name, try list(until: ")")) : .variable(name)
        case .symbol("("):
            let node = try expression()
            try expect(")")
            return node
        case .symbol("["):
            return .array(try list(until: "]"))
        default:
            throw unexpected(token)
        }
    }

    private mutating func list(until close: String) throws -> [ExpressionNode] {
        if take(close) { return [] }
        var items = [try expression()]
        while take(",") { items.append(try expression()) }
        try expect(close)
        return items
    }

    private mutating func take(_ symbol: String) -> Bool {
        guard current == .symbol(symbol) else { return false }
        position += 1
        return true
    }

    private mutating func expect(_ symbol: String) throws {
        guard take(symbol) else { throw ExpressionError("“\(symbol)” is missing") }
    }

    private mutating func skipSeparators() {
        while current == .separator { position += 1 }
    }

    private func unexpected(_ token: ExpressionToken) -> ExpressionError {
        switch token {
        case .number(let number): ExpressionError("“\(number.formatted())” is out of place")
        case .text(let text), .name(let text), .symbol(let text): ExpressionError("“\(text)” is out of place")
        case .separator: ExpressionError("The line ends too soon")
        }
    }
}
