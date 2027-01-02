import SwiftUI

/// Tracking and stabilizing for a video layer.
struct MotionPanel: View {
    var model: EditorModel
    var layer: Layer

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if layer.timeRemap != nil {
                note("Turn off time remapping to track this layer. Pre-compose it first to keep both.")
            } else if let progress = model.trackingProgress {
                HStack {
                    ProgressView("Following motion…", value: progress).font(.callout)
                    Button("Stop", action: model.cancelTracking).buttonStyle(.bordered)
                }
            } else {
                button("Track a Point", "scope") { model.startTracking(.point, on: layer) }
                button("Track a Region", "viewfinder") { model.startTracking(.region, on: layer) }
                Menu {
                    ForEach(Stabilizer.Mode.allCases) { mode in
                        Button(mode.title) { model.stabilize(layer, mode: mode) }
                    }
                } label: {
                    label("Stabilize", "hand.raised")
                }
            }
            ForEach(layer.tracks) { TrackCard(model: model, layer: layer, track: $0) }
            if layer.tracks.isEmpty {
                note("A point follows position. A region also follows turning and size. "
                     + "Use the result to move a layer, a null or a mask.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(theme.secondaryText.color)
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(title, symbol) }.buttonStyle(.plain)
    }

    private func label(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.callout.weight(.medium))
            .foregroundStyle(theme.accent.color)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(theme.raisedPanel.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .contentShape(Rectangle())
    }
}

private struct TrackCard: View {
    var model: EditorModel
    var layer: Layer
    var track: MotionTrack

    @Environment(\.theme) private var theme
    @State private var turns = true
    @State private var grows = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.name).font(.callout.weight(.semibold)).foregroundStyle(theme.text.color)
                    Text("\(track.frames.count) frames, \(confidence)% match")
                        .font(.caption).foregroundStyle(theme.secondaryText.color)
                }
                Spacer()
                applyMenu
                Button("Remove \(track.name)", systemImage: "trash") { model.removeTrack(track.id, from: layer.id) }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(theme.secondaryText.color)
                    .frame(width: 34, height: 36)
            }
            if track.kind == .region {
                Toggle("Follow rotation", isOn: $turns)
                Toggle("Follow size", isOn: $grows)
            }
        }
        .font(.callout)
        .foregroundStyle(theme.text.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(theme.background.color, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
    }

    private var confidence: Int {
        Int((track.frames.reduce(0) { $0 + $1.confidence } / Double(max(track.frames.count, 1)) * 100).rounded())
    }

    private var applyMenu: some View {
        Menu("Apply") {
            if track.kind == .camera {
                ForEach(Stabilizer.Mode.allCases) { mode in
                    Button(mode.title) { model.applyStabilizer(track.id, on: layer.id, mode: mode) }
                }
            } else {
                Button("New Null", systemImage: "dot.squareshape") { apply(.newNull) }
                let layers = model.composition.layers.filter { $0.id != layer.id && !$0.isLocked && $0.content != .camera }
                if !layers.isEmpty {
                    Section("Layer") { ForEach(layers) { other in Button(other.name) { apply(.layer(other.id)) } } }
                }
                if !layer.masks.isEmpty {
                    Section("Mask") { ForEach(layer.masks) { mask in Button(mask.name) { apply(.mask(mask.id)) } } }
                }
            }
        }
        .buttonStyle(.bordered)
    }

    private func apply(_ target: TrackTarget) {
        let isRegion = track.kind == .region
        model.applyTrack(track.id, of: layer.id, to: target, turns: isRegion && turns, grows: isRegion && grows)
    }
}
