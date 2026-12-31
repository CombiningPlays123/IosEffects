import SwiftUI

struct ProjectRow: View {
    var listing: ProjectListing

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            thumbnail.frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(listing.name)
                    .font(.headline)
                    .foregroundStyle(theme.text.color)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(theme.secondaryText.color)
                if let project = listing.project {
                    Text(project.modifiedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText.color)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(theme.panel.color, in: shape)
        .overlay(shape.strokeBorder(theme.border.color))
        .contentShape(shape)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: theme.cornerRadius) }

    private var detail: String {
        guard let settings = listing.project?.mainComposition?.settings else { return "This file can’t be read" }
        return "\(settings.width)×\(settings.height) · \(settings.frameRate.formatted()) fps · "
            + Timecode.string(at: settings.duration, frameRate: settings.frameRate)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let settings = listing.project?.mainComposition?.settings {
            RoundedRectangle(cornerRadius: 4)
                .fill(settings.background.color)
                .strokeBorder(theme.border.color)
                .aspectRatio(settings.aspectRatio, contentMode: .fit)
        } else {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(theme.danger.color)
        }
    }
}
