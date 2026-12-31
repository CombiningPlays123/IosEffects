import SwiftUI

/// Searchable list of every effect and preset, with favorite effects on top.
struct EffectsBrowser: View {
    var onPick: (EffectDefinition) -> Void
    var onPickPreset: (EffectPreset) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("favoriteEffects") private var storedFavorites = ""
    @State private var search = ""
    @State private var showsPresets = false
    @State private var errorMessage: String?

    private let store = PresetStore.shared

    private var favorites: [String] { storedFavorites.split(separator: ",").map(String.init) }

    var body: some View {
        NavigationStack {
            List {
                if showsPresets {
                    presetSection("My Presets", matching(store.presets), canDelete: true)
                    presetSection("Built In", matching(BuiltInPresets.all), canDelete: false)
                } else if search.isEmpty {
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
                if !search.isEmpty && hasNoResults {
                    ContentUnavailableView.search(text: search)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("Show", selection: $showsPresets) {
                    Text("Effects").tag(false)
                    Text("Presets").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(theme.background.color)
            }
            .navigationTitle("Add Effect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(theme.accent.color)
        .onAppear(perform: store.reload)
        .alert("Couldn’t Delete Preset", isPresented: Binding { errorMessage != nil } set: { _ in errorMessage = nil }) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var hasNoResults: Bool {
        showsPresets ? matching(store.presets + BuiltInPresets.all).isEmpty : EffectLibrary.search(search).isEmpty
    }

    private func matching(_ presets: [EffectPreset]) -> [EffectPreset] {
        search.isEmpty ? presets : presets.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    @ViewBuilder
    private func presetSection(_ title: String, _ presets: [EffectPreset], canDelete: Bool) -> some View {
        if !presets.isEmpty {
            Section(title) {
                ForEach(presets) { preset in
                    Button {
                        onPickPreset(preset)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.name).foregroundStyle(theme.text.color)
                            Text(preset.effects.compactMap { $0.definition?.title }.joined(separator: ", "))
                                .font(.caption)
                                .foregroundStyle(theme.secondaryText.color)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        if canDelete {
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(preset) }
                        }
                    }
                }
            }
            .listRowBackground(theme.panel.color)
        }
    }

    private func delete(_ preset: EffectPreset) {
        do {
            try store.delete(preset)
        } catch {
            errorMessage = error.localizedDescription
        }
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
