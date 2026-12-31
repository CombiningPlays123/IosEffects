import SwiftUI

struct HomeView: View {
    var open: (URL) -> Void

    @Environment(ProjectStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    @State private var isCreating = false
    @State private var renaming: ProjectListing?
    @State private var newName = ""
    @State private var deleting: ProjectListing?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(store.listings) { listing in
                    row(for: listing)
                }
            }
            .padding(16)
        }
        .background(theme.background.color)
        .overlay { if store.listings.isEmpty { emptyState } }
        .navigationTitle("IosEffects")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Project", systemImage: "plus") { isCreating = true }
            }
        }
        .onAppear { attempt { try store.refresh() } }
        .onChange(of: scenePhase) { _, phase in
            // Projects can be added or removed in the Files app while we're in the background.
            if phase == .active { attempt { try store.refresh() } }
        }
        .sheet(isPresented: $isCreating) { NewProjectView(onCreate: open) }
        .alert("Rename Project", isPresented: isPresent($renaming), presenting: renaming) { listing in
            TextField("Name", text: $newName)
            Button("Rename") { attempt { try store.rename(listing.url, to: newName) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete Project?", isPresented: isPresent($deleting), presenting: deleting) { listing in
            Button("Delete", role: .destructive) { attempt { try store.delete(listing.url) } }
            Button("Cancel", role: .cancel) {}
        } message: { listing in
            Text("“\(listing.name)” will be permanently deleted.")
        }
        .alert("Something Went Wrong", isPresented: isPresent($errorMessage), presenting: errorMessage) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }

    private func row(for listing: ProjectListing) -> some View {
        Button { open(listing.url) } label: { ProjectRow(listing: listing) }
            .buttonStyle(.plain)
            .disabled(listing.project == nil)
            .contextMenu {
                if listing.project != nil {
                    Button("Rename", systemImage: "pencil") {
                        newName = listing.name
                        renaming = listing
                    }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        attempt { try store.duplicate(listing.url) }
                    }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = listing }
            }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "diamond")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(theme.accent.color)
            Text("No projects yet")
                .font(.headline)
                .foregroundStyle(theme.text.color)
            Button("New Project") { isCreating = true }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(theme.onAccent.color)
        }
    }

    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { errorMessage = error.localizedDescription }
    }

    private func isPresent<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding { item.wrappedValue != nil } set: { if !$0 { item.wrappedValue = nil } }
    }
}
