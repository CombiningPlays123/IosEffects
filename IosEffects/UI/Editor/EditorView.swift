import SwiftUI

/// Loads a project, then shows the workspace.
struct EditorView: View {
    var projectURL: URL

    @Environment(ProjectStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var model: EditorModel?
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            theme.background.color.ignoresSafeArea()
            if let model {
                WorkspaceView(model: model)
            } else if let errorMessage {
                ContentUnavailableView("Can’t Open Project", systemImage: "exclamationmark.triangle",
                                       description: Text(errorMessage))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard model == nil else { return }
            do {
                model = EditorModel(project: try store.load(projectURL), url: projectURL, store: store)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
