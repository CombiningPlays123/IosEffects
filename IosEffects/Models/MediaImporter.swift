import AVFoundation
import UniformTypeIdentifiers

enum MediaImportError: LocalizedError {
    case unsupported

    var errorDescription: String? { "This file isn’t a video or picture IosEffects can read." }
}

/// Copies media into a project package and finds out what it is.
enum MediaImporter {
    static let folderName = "Media"

    static func directory(in project: URL) -> URL {
        project.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// Copies `source` and describes it. Nothing is left behind when it can't be used.
    static func add(_ source: URL, to project: URL) async throws -> FootageContent {
        let isScoped = source.startAccessingSecurityScopedResource()
        defer { if isScoped { source.stopAccessingSecurityScopedResource() } }
        let folder = directory(in: project)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = available(source.lastPathComponent, in: folder)
        try FileManager.default.copyItem(at: source, to: target)
        do {
            return try await describe(target)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }

    static func describe(_ url: URL) async throws -> FootageContent {
        if let image = FootageStore.still(url, maxSide: 4096) {
            return FootageContent(fileName: url.lastPathComponent, kind: .image, width: image.width,
                                  height: image.height)
        }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first else {
            throw MediaImportError.unsupported
        }
        let (size, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        guard size.width >= 1, size.height >= 1, duration.isFinite, duration > 0 else {
            throw MediaImportError.unsupported
        }
        let isSideways = VideoReader.quarterTurns(transform) % 2 == 1
        return FootageContent(fileName: url.lastPathComponent, kind: .video,
                              width: Int(isSideways ? size.height : size.width),
                              height: Int(isSideways ? size.width : size.height),
                              duration: duration, frameRate: rate > 0 ? Double(rate) : 30)
    }

    private static func available(_ name: String, in folder: URL) -> URL {
        let original = folder.appending(path: name)
        let base = original.deletingPathExtension().lastPathComponent, type = original.pathExtension
        var candidate = original, number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appending(path: type.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(type)")
            number += 1
        }
        return candidate
    }
}
