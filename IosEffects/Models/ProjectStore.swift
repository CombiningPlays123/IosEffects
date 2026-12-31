import Foundation
import Observation

/// A project found on disk. `project` is `nil` when its file can't be read.
struct ProjectListing: Identifiable, Equatable {
    var url: URL
    var project: Project?

    var id: URL { url }
    var name: String { project?.name ?? url.deletingPathExtension().lastPathComponent }
}

enum ProjectStoreError: LocalizedError {
    case emptyName
    case newerFormat

    var errorDescription: String? {
        switch self {
        case .emptyName: "Enter a project name."
        case .newerFormat: "This project was made with a newer version of IosEffects."
        }
    }
}

/// Reads and writes `.iefx` packages: folders holding `project.json` and, later, imported media.
@MainActor
@Observable
final class ProjectStore {
    static let fileExtension = "iefx"
    private static let documentName = "project.json"

    private(set) var listings: [ProjectListing] = []
    private let directory: URL

    init(directory: URL = .documentsDirectory) {
        self.directory = directory
    }

    func refresh() throws {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        listings = urls
            .filter { $0.pathExtension == Self.fileExtension }
            .map { ProjectListing(url: $0, project: try? load($0)) }
            .sorted { ($0.project?.modifiedAt ?? .distantPast) > ($1.project?.modifiedAt ?? .distantPast) }
    }

    func load(_ url: URL) throws -> Project {
        let data = try Data(contentsOf: url.appending(path: Self.documentName))
        let project = try JSONDecoder().decode(Project.self, from: data)
        guard project.formatVersion <= Project.currentFormatVersion else { throw ProjectStoreError.newerFormat }
        return project
    }

    func save(_ project: Project, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(project)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try data.write(to: url.appending(path: Self.documentName), options: .atomic)
    }

    @discardableResult
    func create(name: String, settings: CompositionSettings) throws -> URL {
        let name = try validated(name)
        let url = availableURL(for: name)
        try save(Project(name: name, settings: settings), to: url)
        try refresh()
        return url
    }

    func rename(_ url: URL, to newName: String) throws {
        var project = try load(url)
        project.name = try validated(newName)
        project.modifiedAt = Date()
        try save(project, to: url)
        if Self.fileName(for: project.name) != url.deletingPathExtension().lastPathComponent {
            try FileManager.default.moveItem(at: url, to: availableURL(for: project.name))
        }
        try refresh()
    }

    func duplicate(_ url: URL) throws {
        var project = try load(url)
        project.id = UUID()
        project.name += " copy"
        project.modifiedAt = Date()
        let copy = availableURL(for: project.name)
        try FileManager.default.copyItem(at: url, to: copy)
        try save(project, to: copy)
        try refresh()
    }

    func delete(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
        try refresh()
    }

    private func validated(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProjectStoreError.emptyName }
        return trimmed
    }

    private func availableURL(for name: String) -> URL {
        let base = Self.fileName(for: name)
        var candidate = base
        var number = 2
        while true {
            let url = directory.appending(path: "\(candidate).\(Self.fileExtension)", directoryHint: .isDirectory)
            if !FileManager.default.fileExists(atPath: url.path) { return url }
            candidate = "\(base) \(number)"
            number += 1
        }
    }

    private static func fileName(for name: String) -> String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters))
            .joined(separator: "-")
        // A leading dot would hide the project; the length cap stays inside the 255 byte file name limit.
        let visible = String(cleaned.drop { $0 == "." }.prefix(60))
        return visible.isEmpty ? "Project" : visible
    }
}
