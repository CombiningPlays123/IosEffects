import SwiftUI

struct PresetCard: View {
    var preset: CompositionPreset
    var isSelected: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 6) {
            icon.frame(height: 44)
            Text(preset.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.text.color)
            Text(preset.size.map { "\($0.width)×\($0.height)" } ?? preset.detail)
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.secondaryText.color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(theme.raisedPanel.color, in: shape)
        .overlay(shape.strokeBorder(isSelected ? theme.accent.color : theme.border.color,
                                    lineWidth: isSelected ? 2 : 1))
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: theme.cornerRadius) }

    @ViewBuilder
    private var icon: some View {
        let tint = isSelected ? theme.accent.color : theme.secondaryText.color
        if let size = preset.size {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(tint, lineWidth: 2)
                .aspectRatio(Double(size.width) / Double(size.height), contentMode: .fit)
        } else {
            Image(systemName: "slider.horizontal.3")
                .font(.title2)
                .foregroundStyle(tint)
        }
    }
}
