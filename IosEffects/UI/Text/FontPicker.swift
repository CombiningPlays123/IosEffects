import SwiftUI
import UniformTypeIdentifiers

/// Every font on the phone, plus the user's own files.
struct FontPicker: View {
    var selection: String
    var onPick: (String) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var installed: [FontFamily] = []
    @State private var isImporting = false
    @State private var errorMessage: String?

    private let library = FontLibrary.shared

    var body: some View {
        NavigationStack {
            List {
                let mine = library.imported.filter { matches($0.family) }
                if !mine.isEmpty {
                    Section("My Fonts") {
                        ForEach(mine, id: \.url) { item in
                            row(item.family).swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    attempt { try library.remove(item.url) }
                                }
                            }
                        }
                    }
                    .listRowBackground(theme.panel.color)
                }
                section("System", FontLibrary.system)
                section("All Fonts", installed)
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.color)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
            .navigationTitle("Font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Import", systemImage: "square.and.arrow.down") { isImporting = true }
                }
            }
        }
        .tint(theme.accent.color)
        .onAppear { installed = library.installed }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.font]) { result in
            attempt {
                onPick(try library.importFont(from: try result.get()))
                dismiss()
            }
        }
        .alert("Font Problem", isPresented: Binding { errorMessage != nil } set: { _ in errorMessage = nil }) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func matches(_ family: FontFamily) -> Bool {
        search.isEmpty || family.name.localizedCaseInsensitiveContains(search)
    }

    private func attempt(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ families: [FontFamily]) -> some View {
        let families = families.filter(matches)
        if !families.isEmpty {
            Section(title) { ForEach(families) { row($0) } }
                .listRowBackground(theme.panel.color)
        }
    }

    @ViewBuilder
    private func row(_ family: FontFamily) -> some View {
        if family.styles.count == 1 {
            button(family.name, family.styles[0].id)
        } else {
            DisclosureGroup {
                ForEach(family.styles) { button($0.title, $0.id) }
            } label: {
                let sample = family.styles.first { $0.title == "Regular" } ?? family.styles[0]
                Text(family.name)
                    .font(Font(FontName.font(sample.id, size: 18)))
                    .foregroundStyle(theme.text.color)
            }
        }
    }

    private func button(_ title: String, _ font: String) -> some View {
        Button {
            onPick(font)
            dismiss()
        } label: {
            HStack {
                Text(title).font(Font(FontName.font(font, size: 18))).foregroundStyle(theme.text.color)
                Spacer()
                if font == selection { Image(systemName: "checkmark").foregroundStyle(theme.accent.color) }
            }
            .frame(minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
