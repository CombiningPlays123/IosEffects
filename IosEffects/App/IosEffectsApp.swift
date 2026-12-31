import SwiftUI

@main
struct IosEffectsApp: App {
    @State private var store = ProjectStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(\.theme, .darkPro)
        }
    }
}
