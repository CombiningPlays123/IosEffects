import CoreText
import Observation
import UIKit

struct FontFamily: Identifiable {
    struct Style: Identifiable {
        /// What `TextContent.font` stores.
        var id: String
        var title: String
    }

    var name: String
    var styles: [Style]
    var id: String { name }
}

/// Every font the app can use, including ones the user brought in. Those live in Documents/Fonts.
@MainActor
@Observable
final class FontLibrary {
    static let shared = FontLibrary()

    struct ImportError: LocalizedError {
        var errorDescription: String? { "That file isn’t a font this iPhone can read. Choose a TTF or OTF file." }
    }

    private(set) var imported: [(url: URL, family: FontFamily)] = []
    /// Goes up when fonts come or go, since text may then look different.
    private(set) var revision = 0
    private let directory: URL

    init(directory: URL = .documentsDirectory.appending(path: "Fonts")) {
        self.directory = directory
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files { register(file) }
    }

    static let system: [FontFamily] = FontName.designs.map { design in
        FontFamily(name: design.title, styles: FontName.weights.map {
            FontFamily.Style(id: FontName.system(design: design.id, weight: $0.id), title: $0.title)
        })
    }

    /// Families that come with iOS, without the imported ones.
    var installed: [FontFamily] {
        let mine = Set(imported.flatMap { $0.family.styles.map(\.id) })
        return UIFont.familyNames.sorted().compactMap { family in
            let styles = UIFont.fontNames(forFamilyName: family).filter { !mine.contains($0) }.map {
                FontFamily.Style(id: $0, title: Self.styleTitle($0))
            }
            return styles.isEmpty ? nil : FontFamily(name: family, styles: styles)
        }
    }

    /// Copies a font file into the app. Returns the name of its first style.
    @discardableResult
    func importFont(from source: URL) throws -> String {
        let isScoped = source.startAccessingSecurityScopedResource()
        defer { if isScoped { source.stopAccessingSecurityScopedResource() } }
        guard !Self.names(in: source).isEmpty else { throw ImportError() }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = directory.appending(path: source.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) { try remove(target) }
        try FileManager.default.copyItem(at: source, to: target)
        guard let name = register(target) else {
            try? FileManager.default.removeItem(at: target)
            throw ImportError()
        }
        return name
    }

    func remove(_ url: URL) throws {
        CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
        try FileManager.default.removeItem(at: url)
        imported.removeAll { $0.url.lastPathComponent == url.lastPathComponent }
        fontsChanged()
    }

    @discardableResult
    private func register(_ url: URL) -> String? {
        let names = Self.names(in: url)
        guard let first = names.first else { return nil }
        // Fails harmlessly when the font is already there.
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard let font = UIFont(name: first, size: 12) else { return nil }
        imported.append((url, FontFamily(name: font.familyName, styles: names.map {
            FontFamily.Style(id: $0, title: Self.styleTitle($0))
        })))
        fontsChanged()
        return first
    }

    private func fontsChanged() {
        revision += 1
        TextLayout.clearCache()
    }

    private static func names(in url: URL) -> [String] {
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
        return descriptors.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }
    }

    private static func styleTitle(_ name: String) -> String {
        UIFont(name: name, size: 12)?.fontDescriptor.object(forKey: .face) as? String ?? name
    }
}
