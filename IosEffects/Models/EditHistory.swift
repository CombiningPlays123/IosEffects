import Foundation

/// One undoable edit. Projects are value types, so both sides share storage for everything unchanged.
struct EditCommand {
    var name: String
    var before: Project
    var after: Project
    /// Consecutive commands with the same key (one drag, for example) become a single undo step.
    var mergeKey: String?
}

struct EditHistory {
    private static let limit = 200

    private(set) var undoStack: [EditCommand] = []
    private(set) var redoStack: [EditCommand] = []
    private var canMerge = false

    mutating func record(_ command: EditCommand) {
        redoStack.removeAll()
        if canMerge, let key = command.mergeKey, undoStack.last?.mergeKey == key {
            undoStack[undoStack.count - 1].after = command.after
        } else {
            undoStack.append(command)
            if undoStack.count > Self.limit { undoStack.removeFirst() }
        }
        canMerge = command.mergeKey != nil
    }

    /// Call when a gesture ends so the next one gets its own undo step.
    mutating func endMerging() { canMerge = false }

    mutating func undo() -> Project? {
        guard let command = undoStack.popLast() else { return nil }
        redoStack.append(command)
        canMerge = false
        return command.before
    }

    mutating func redo() -> Project? {
        guard let command = redoStack.popLast() else { return nil }
        undoStack.append(command)
        canMerge = false
        return command.after
    }
}
