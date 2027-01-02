import SwiftUI

@main
struct IosEffectsApp: App {
    @State private var store = ProjectStore()

    init() {
        // Imported fonts have to be registered before the first text is drawn.
        _ = FontLibrary.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(\.theme, .darkPro)
        }
    }
}
