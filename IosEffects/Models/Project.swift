import Foundation

struct Project: Codable, Equatable, Identifiable, Sendable {
    /// Raise this when an older app version could no longer read the file correctly.
    static let currentFormatVersion = 1

    var formatVersion = Project.currentFormatVersion
    var id = UUID()
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var compositions: [Composition]
    var mainCompositionID: UUID

    init(name: String, settings: CompositionSettings, now: Date = Date()) {
        let main = Composition(name: "Main", settings: settings.clamped)
        self.name = name
        createdAt = now
        modifiedAt = now
        compositions = [main]
        mainCompositionID = main.id
    }

    var mainComposition: Composition? {
        compositions.first { $0.id == mainCompositionID }
    }
}
