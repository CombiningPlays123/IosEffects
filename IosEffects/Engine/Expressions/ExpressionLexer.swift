import Foundation

enum ExpressionToken: Equatable {
    case number(Double)
    case text(String)
    case name(String)
    case symbol(String)
    /// `;` or a line break outside brackets.
    case separator
}

enum ExpressionLexer {
    private static let pairs: Set<String> = ["==", "!=", "<=", ">=", "&&", "||"]
    private static let singles: Set<Character> = Set("+-*/%()[],?:<>=!.")

    static func tokens(in source: String) throws -> [ExpressionToken] {
        let characters = Array(source)
        var tokens: [ExpressionToken] = []
        var index = 0
        var depth = 0

        func peek(_ offset: Int = 0) -> Character? {
            characters.indices.contains(index + offset) ? characters[index + offset] : nil
        }
        func isDigit(_ character: Character?) -> Bool { character.map { ("0"..."9").contains($0) } ?? false }
        func isNamePart(_ character: Character?) -> Bool {
            character.map { $0.isLetter || $0 == "_" || $0 == "$" || isDigit($0) } ?? false
        }

        while let character = peek() {
            if character.isNewline || character == ";" {
                if depth == 0 { tokens.append(.separator) }
                index += 1
            } else if character.isWhitespace {
                index += 1
            } else if character == "/", peek(1) == "/" {
                while let next = peek(), !next.isNewline { index += 1 }
            } else if isDigit(character) || (character == "." && isDigit(peek(1))) {
                var digits = ""
                while let next = peek(), isDigit(next) || next == "." {
                    digits.append(next)
                    index += 1
                }
                guard let number = Double(digits) else { throw ExpressionError("“\(digits)” isn’t a number") }
                tokens.append(.number(number))
            } else if isNamePart(character) {
                var name = ""
                while let next = peek(), isNamePart(next) {
                    name.append(next)
                    index += 1
                }
                tokens.append(.name(name))
            } else if "\"'“”‘’".contains(character) {
                // iPhone keyboards type curly quotes, so accept any mix of them.
                let closers = "\"“”".contains(character) ? "\"“”" : "'‘’"
                var text = ""
                index += 1
                while let next = peek(), !closers.contains(next) {
                    text.append(next)
                    index += 1
                }
                guard peek() != nil else { throw ExpressionError("A quotation mark is never closed") }
                index += 1
                tokens.append(.text(text))
            } else if let next = peek(1), pairs.contains(String([character, next])) {
                tokens.append(.symbol(String([character, next])))
                index += 2
            } else if singles.contains(character) {
                if "([".contains(character) { depth += 1 }
                if ")]".contains(character) { depth = max(depth - 1, 0) }
                tokens.append(.symbol(String(character)))
                index += 1
            } else {
                throw ExpressionError("“\(character)” can’t be used here")
            }
        }
        return tokens
    }
}
