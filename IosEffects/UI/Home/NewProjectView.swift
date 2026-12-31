import SwiftUI

struct NewProjectView: View {
    var onCreate: (URL) -> Void

    @Environment(ProjectStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var name = "Untitled"
    @State private var preset = CompositionPreset.vertical
    @State private var settings = CompositionSettings(width: 1080, height: 1920)
    @State private var errorMessage: String?

    private static let frameRates: [Double] = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60]

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Project name", text: $name)
                }
                Section("Composition") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(CompositionPreset.allCases) { option in
                            Button { select(option) } label: {
                                PresetCard(preset: option, isSelected: option == preset)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if preset == .custom {
                        numberRow("Width", value: $settings.width, unit: "px")
                        numberRow("Height", value: $settings.height, unit: "px")
                    }
                }
                Section {
                    Picker("Frame rate", selection: $settings.frameRate) {
                        ForEach(Self.frameRates, id: \.self) { Text("\($0.formatted()) fps").tag($0) }
                    }
                    numberRow("Duration", value: $settings.duration, unit: "sec")
                    ColorPicker("Background", selection: background, supportsOpacity: false)
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(theme.danger.color)
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.color)
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Create", action: create) }
            }
        }
        .tint(theme.accent.color)
    }

    private var background: Binding<Color> {
        Binding { settings.background.color } set: { settings.background = RGBA($0) }
    }

    private func numberRow(_ title: String, value: Binding<Int>, unit: String) -> some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: value, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                Text(unit)
            }
        }
    }

    private func numberRow(_ title: String, value: Binding<Double>, unit: String) -> some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: value, format: .number.grouping(.never))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(unit)
            }
        }
    }

    private func select(_ option: CompositionPreset) {
        preset = option
        if let size = option.size {
            settings.width = size.width
            settings.height = size.height
        }
    }

    private func create() {
        // Number fields commit when they lose focus, so end editing before reading them.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { @MainActor in
            do {
                let url = try store.create(name: name, settings: settings)
                dismiss()
                onCreate(url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
