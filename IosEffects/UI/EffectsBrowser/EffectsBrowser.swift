import SwiftUI

/// Searchable list of every effect, with favorites on top.
struct EffectsBrowser: View {
    var onPick: (EffectDefinition) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("favoriteEffects") private var storedFavorites = ""
    @State private var search = ""

    private var favorites: [String] { storedFavorites.split(separator: ",").map(String.init) }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    section("Favorites", EffectLibrary.all.filter { favorites.contains($0.id) })
                    ForEach(EffectCategory.allCases) { category in
                        section(category.title, EffectLibrary.all.filter { $0.category == category })
                    }
                } else {
                    section("Results", EffectLibrary.search(search))
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.color)
            .overlay {
                if !search.isEmpty && EffectLibrary.search(search).isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search effects")
            .navigationTitle("Add Effect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(theme.accent.color)
    }

    @ViewBuilder
    private func section(_ title: String, _ effects: [EffectDefinition]) -> some View {
        if !effects.isEmpty {
            Section(title) {
                ForEach(effects) { row($0) }
            }
            .listRowBackground(theme.panel.color)
        }
    }

    private func row(_ effect: EffectDefinition) -> some View {
        let isFavorite = favorites.contains(effect.id)
        return HStack {
            Button {
                onPick(effect)
                dismiss()
            } label: {
                Text(effect.title)
                    .foregroundStyle(theme.text.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            Button {
                storedFavorites = (isFavorite ? favorites.filter { $0 != effect.id } : favorites + [effect.id])
                    .joined(separator: ",")
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? theme.keyframe.color : theme.secondaryText.color)
                    .frame(width: 34, height: 30)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
        }
        .buttonStyle(.plain)
    }
}
