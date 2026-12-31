import SwiftUI

/// Drag left or right to change the value, or tap to type one.
struct ScrubbableNumber: View {
    var title: String
    var value: Double
    var unit = ""
    /// Change per point of movement.
    var step = 1.0
    var onChange: (Double) -> Void
    var onEnd: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @State private var valueAtStart = 0.0
    @State private var isTyping = false
    @State private var text = ""

    /// Small steps need more decimals.
    private var digits: Int { step < 0.01 ? 3 : step < 0.1 ? 2 : 1 }

    private var formatted: String {
        value.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never))
    }

    var body: some View {
        Text(formatted + unit)
            .font(.callout.monospacedDigit())
            .foregroundStyle(isEnabled ? theme.accent.color : theme.secondaryText.color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(minWidth: 58, minHeight: 34)
            .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                if isEnabled {
                    TouchSurface(isHorizontalOnly: true, onTap: { _ in startTyping() }, onPan: scrub)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityValue(formatted + unit)
            .accessibilityAdjustableAction { direction in
                onChange(value + (direction == .increment ? step : -step))
                onEnd()
            }
            .accessibilityAction(.default, startTyping)
            .alert(title, isPresented: $isTyping) {
                TextField(title, text: $text).keyboardType(.numbersAndPunctuation)
                Button("Set", action: commit)
                Button("Cancel", role: .cancel) {}
            }
    }

    private func startTyping() {
        text = formatted
        isTyping = true
    }

    private func commit() {
        // Decimal commas are normal on many keyboards.
        guard let number = Double(text.replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespaces)), number.isFinite else { return }
        onChange(number)
        onEnd()
    }

    private func scrub(_ gesture: PanGesture) {
        if gesture.phase == .began { valueAtStart = value }
        let moved = valueAtStart + gesture.translation.width * step
        let precision = pow(10, Double(digits))
        onChange((moved * precision).rounded() / precision)
        if gesture.phase == .ended { onEnd() }
    }
}
