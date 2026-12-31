import SwiftUI

/// Opens a project and shows its empty composition frame. The editing panels arrive in Phase 2.
struct EditorView: View {
    var projectURL: URL

    @Environment(ProjectStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var project: Project?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            if let settings = project?.mainComposition?.settings {
                Rectangle()
                    .fill(settings.background.color)
                    .strokeBorder(theme.border.color)
                    .aspectRatio(settings.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text("\(settings.width)×\(settings.height) · \(settings.frameRate.formatted()) fps")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(theme.secondaryText.color)
                Text("The timeline and editing tools arrive in the next build.")
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryText.color)
            } else if let errorMessage {
                ContentUnavailableView("Can’t Open Project", systemImage: "exclamationmark.triangle",
                                       description: Text(errorMessage))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.background.color)
        .navigationTitle(project?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            do { project = try store.load(projectURL) } catch { errorMessage = error.localizedDescription }
        }
    }
}
