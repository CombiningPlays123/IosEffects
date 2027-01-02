import SwiftUI

/// Every built-in text animation, grouped by when to use it.
struct TextPresetPicker: View {
    var onPick: (TextPreset) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var matches: [TextPreset] {
        search.isEmpty ? BuiltInTextPresets.all : BuiltInTextPresets.all.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.note.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(TextPreset.Group.allCases) { group in
                    let presets = matches.filter { $0.group == group }
                    if !presets.isEmpty {
                        Section(group.title) { ForEach(presets) { row($0) } }
                            .listRowBackground(theme.panel.color)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.color)
            .overlay { if matches.isEmpty { ContentUnavailableView.search(text: search) } }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .navigationTitle("Text Animations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(theme.accent.color)
    }

    private func row(_ preset: TextPreset) -> some View {
        Button {
            onPick(preset)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name).foregroundStyle(theme.text.color)
                    Text(preset.note).font(.caption).foregroundStyle(theme.secondaryText.color)
                }
                Spacer()
                if preset.isPerCharacter3D {
                    Text("3D").font(.caption2.bold()).foregroundStyle(theme.accent.color)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
