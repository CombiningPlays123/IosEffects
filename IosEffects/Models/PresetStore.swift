import Foundation
import Observation

/// The user's own effect presets, one JSON file each in Documents/Presets.
@MainActor
@Observable
final class PresetStore {
    static let shared = PresetStore()

    private(set) var presets: [EffectPreset] = []
    private let directory: URL

    init(directory: URL = .documentsDirectory.appending(path: "Presets")) {
        self.directory = directory
        reload()
    }

    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        presets = urls
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(EffectPreset.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func save(_ preset: EffectPreset) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(preset).write(to: url(of: preset), options: .atomic)
        reload()
    }

    func delete(_ preset: EffectPreset) throws {
        try FileManager.default.removeItem(at: url(of: preset))
        reload()
    }

    private func url(of preset: EffectPreset) -> URL {
        directory.appending(path: preset.id.uuidString).appendingPathExtension("json")
    }
}
