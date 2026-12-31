import SwiftUI

struct ExpressionEditor: View {
    var model: EditorModel
    var target: PropertyReference

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var expression = PropertyExpression(source: "")

    private static let examples: [(title: String, source: String)] = [
        ("Wiggle", "wiggle(2, 30)"),
        ("Loop", "loopOut(\"cycle\")"),
        ("Ping-pong", "loopOut(\"pingpong\")"),
        ("Drift", "value + time * 50"),
        ("Sway", "value + sin(time * 3) * 40"),
        ("Stagger", "value + index * 20")
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                TextEditor(text: $expression.source)
                    .font(.body.monospaced())
                    .foregroundStyle(theme.text.color)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 90, maxHeight: 180)
                    .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
                    .accessibilityLabel("Expression")
                status
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Self.examples, id: \.title) { example in
                            Button(example.title) { expression.source = example.source }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                Text("Use value, time, index, wiggle, loopIn, loopOut, linear, ease, clamp, min, max, and math such as sin and round.")
                    .font(.footnote)
                    .foregroundStyle(theme.secondaryText.color)
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(theme.background.color)
            .navigationTitle(model.composition.property(target)?.property.title ?? "Expression")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        expression.isEnabled = true
                        model.setExpression(isBlank ? nil : expression, for: target)
                        dismiss()
                    }
                    .disabled(!isBlank && !isWorking)
                }
            }
        }
        .tint(theme.accent.color)
        .onAppear {
            if let found = model.composition.property(target),
               let existing = found.property.read(found.layer).expression { expression = existing }
        }
    }

    private var isBlank: Bool { expression.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var isWorking: Bool {
        if case .success = model.test(expression, on: target) { true } else { false }
    }

    @ViewBuilder
    private var status: some View {
        if isBlank {
            Text("Type an expression or start from an example.").foregroundStyle(theme.secondaryText.color)
        } else {
            switch model.test(expression, on: target) {
            case .success(let values):
                Text("Now: " + values.map { $0.formatted(.number.precision(.fractionLength(0...1))) }
                    .joined(separator: ", "))
                    .monospacedDigit()
                    .foregroundStyle(theme.accent.color)
            case .failure(let error):
                Label(error.message, systemImage: "exclamationmark.triangle").foregroundStyle(theme.danger.color)
            }
        }
    }
}
