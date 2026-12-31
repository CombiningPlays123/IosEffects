import SwiftUI

struct RootView: View {
    @Environment(\.theme) private var theme
    @Environment(ProjectStore.self) private var store
    @State private var path: [URL] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView { path.append($0) }
                .navigationDestination(for: URL.self) { EditorView(projectURL: $0) }
        }
        .tint(theme.accent.color)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        #if DEBUG
        .task {
            if DemoProject.screen != nil, path.isEmpty, let url = try? DemoProject.create(in: store) { path = [url] }
        }
        #endif
    }
}
