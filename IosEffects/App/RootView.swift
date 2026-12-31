import SwiftUI

struct RootView: View {
    @Environment(\.theme) private var theme
    @State private var path: [URL] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView { path.append($0) }
                .navigationDestination(for: URL.self) { EditorView(projectURL: $0) }
        }
        .tint(theme.accent.color)
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
}
