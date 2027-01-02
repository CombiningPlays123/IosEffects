import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Where the next import comes from.
enum MediaSource {
    case photos, files
}

/// A picked photo or video, as a temporary file.
private struct PickedMedia: Transferable {
    var url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie, importing: receive)
        FileRepresentation(importedContentType: .image, importing: receive)
    }

    /// The file is gone once this returns, so it's copied first.
    @Sendable private static func receive(_ file: ReceivedTransferredFile) throws -> PickedMedia {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: file.file.lastPathComponent)
        try FileManager.default.copyItem(at: file.file, to: copy)
        return PickedMedia(url: copy)
    }
}

/// Shows the Photos or Files picker, then adds what was chosen as layers.
struct MediaPicker: ViewModifier {
    var model: EditorModel
    @Binding var source: MediaSource?

    @Environment(\.theme) private var theme
    @State private var items: [PhotosPickerItem] = []
    @State private var isImporting = false
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: shows(.photos), selection: $items, matching: .any(of: [.videos, .images]))
            .fileImporter(isPresented: shows(.files), allowedContentTypes: [.movie, .image],
                          allowsMultipleSelection: true) { result in
                do {
                    let urls = try result.get()
                    run { for url in urls { try await model.importMedia(url) } }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .onChange(of: items) { _, picked in
                guard !picked.isEmpty else { return }
                items = []
                run {
                    for item in picked {
                        guard let media = try await item.loadTransferable(type: PickedMedia.self) else {
                            throw MediaImportError.unsupported
                        }
                        defer { try? FileManager.default.removeItem(at: media.url.deletingLastPathComponent()) }
                        try await model.importMedia(media.url)
                    }
                }
            }
            .overlay {
                if isImporting {
                    ProgressView("Importing…")
                        .padding(20)
                        .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                }
            }
            .alert("Couldn’t Import", isPresented: Binding { errorMessage != nil } set: { _ in errorMessage = nil }) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    private func shows(_ kind: MediaSource) -> Binding<Bool> {
        Binding { source == kind } set: { if !$0, source == kind { source = nil } }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        isImporting = true
        Task { @MainActor in
            do { try await work() } catch { errorMessage = error.localizedDescription }
            isImporting = false
        }
    }
}
