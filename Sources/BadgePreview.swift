import SwiftUI

/// A sample title bar. Trying a different state never acts on a real window.
struct BadgePreview: View {
    let appearance: BadgeAppearance
    let side: BadgeSide
    let showFlying: Bool
    let showPerched: Bool
    @Environment(\.colorScheme) private var scheme
    private enum Sample { case unperched, perched, inactive }
    @State private var sample = Sample.unperched
    private var perched: Bool { sample != .unperched }
    private var active: Bool { sample != .inactive }
    private var visible: Bool { perched ? showPerched : showFlying }
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(active ? color : .gray.opacity(0.5)).frame(width: 12, height: 12)
                }
                if side == .left { robin }
                Spacer()
                if side == .right { robin }
            }
            .frame(height: 38)
            .padding(.horizontal, 13)
            .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.separator))
            .overlay {
                Text(visible ? (perched ? "Click the robin to unperch" : "Click the robin to perch") : "Sample window")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 100)
                    .foregroundStyle(active ? .primary : .secondary)
                    .allowsHitTesting(false)
            }
            Picker("Preview", selection: $sample) {
                Text("Unperched").tag(Sample.unperched)
                Text("Perched").tag(Sample.perched)
                Text("Perched, inactive").tag(Sample.inactive)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .onAppear {
            if appearance.fadeInactive && showPerched { sample = .inactive }
            else if !showFlying { sample = .perched }
        }
        .onChange(of: appearance.fadeInactive) { _, _ in sample = .inactive }
        .onChange(of: showFlying) { _, _ in sample = .unperched }
        .onChange(of: showPerched) { _, _ in sample = .perched }
    }

    @ViewBuilder private var robin: some View {
        if visible,
           let image = BadgeArtwork.image(perched: perched, dark: scheme == .dark,
                                           color: appearance.usesColor(perched: perched, active: active)) {
            Button {
                sample = perched ? .unperched : .perched
            } label: {
                Image(nsImage: image)
                    .opacity(perched == hovering ? 0.85 : 1)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityLabel(perched ? "Unperch sample window" : "Perch sample window")
            .help(perched ? "Unperch sample window" : "Perch sample window")
        }
    }
}
