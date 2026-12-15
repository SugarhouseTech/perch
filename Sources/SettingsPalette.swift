import SwiftUI

/// The robin's breast, blue-grey feathers and the sky in the app icon.
/// Text and separators keep their system contrast and accessibility settings.
struct SettingsPalette {
    let dark: Bool

    init(_ scheme: ColorScheme) { dark = scheme == .dark }

    var paper: Color { dark ? Color(white: 0.13) : Color(red: 1, green: 0.985, blue: 0.95) }
    var mist: Color {
        dark ? Color(red: 0.10, green: 0.17, blue: 0.19) : Color(red: 0.87, green: 0.95, blue: 0.94)
    }
    var sunrise: Color {
        dark ? Color(red: 0.25, green: 0.18, blue: 0.14) : Color(red: 1, green: 0.91, blue: 0.75)
    }
    var teal: Color {
        dark ? Color(red: 0.34, green: 0.85, blue: 0.84) : Color(red: 0, green: 0.40, blue: 0.43)
    }

    func icon(_ pane: SettingsPane) -> Color {
        switch pane {
        case .general: Color(red: 0.31, green: 0.44, blue: 0.55)
        case .behavior: Color(red: 0.85, green: 0.32, blue: 0.06)
        case .apps: Color(red: 0.02, green: 0.49, blue: 0.50)
        #if PERCH_DIRECT
        case .license: Color(red: 0.63, green: 0.43, blue: 0.10)
        #endif
        }
    }
}

struct SettingsSidebar: View {
    @Binding var pane: SettingsPane
    let palette: SettingsPalette
    @FocusState private var focused: SettingsPane?

    var body: some View {
        VStack(spacing: 3) {
            ForEach(SettingsPane.allCases, id: \.self) { item in
                let selected = pane == item
                Button {
                    pane = item
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 23, height: 23)
                            .background(palette.icon(item), in: RoundedRectangle(cornerRadius: 6))
                            .accessibilityHidden(true)
                        Text(item.title)
                            .fontWeight(selected ? .semibold : .regular)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.teal.opacity(selected ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focused($focused, equals: item)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .onMoveCommand { direction in
            let items = SettingsPane.allCases
            guard let index = items.firstIndex(of: focused ?? pane) else { return }
            switch direction {
            case .down: pane = items[min(index + 1, items.count - 1)]
            case .up: pane = items[max(index - 1, 0)]
            default: return
            }
            focused = pane
        }
        .padding(10)
        .frame(width: 198)
        .background(alignment: .bottom) {
            horizon.frame(height: 118).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [palette.paper, palette.mist],
                                   startPoint: .top, endPoint: .bottom))
    }

    // Keep the illustration below the controls, even on a short display.
    private var horizon: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            context.fill(Path(ellipseIn: CGRect(x: 125, y: 28, width: 44, height: 44)),
                         with: .color(.orange.opacity(palette.dark ? 0.52 : 0.45)))
            for (x, y, span) in [(77.0, 16.0, 8.0), (98.0, 26.0, 5.5)] {
                var bird = Path()
                bird.move(to: CGPoint(x: x - span, y: y))
                bird.addQuadCurve(to: CGPoint(x: x, y: y + span * 0.45),
                                  control: CGPoint(x: x - span * 0.4, y: y - 1))
                bird.addQuadCurve(to: CGPoint(x: x + span, y: y - 1),
                                  control: CGPoint(x: x + span * 0.3, y: y - 1))
                context.stroke(bird, with: .color(palette.teal.opacity(0.65)),
                               style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
            func ridge(_ points: [CGPoint], color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for point in points { path.addLine(to: point) }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            ridge([.init(x: 0, y: 49), .init(x: 32, y: 62), .init(x: 64, y: 40),
                   .init(x: 78, y: 53), .init(x: 88, y: 49), .init(x: 121, y: 76),
                   .init(x: 171, y: 49), .init(x: w, y: 60)], color: palette.icon(.general).opacity(0.27))
            ridge([.init(x: 0, y: 83), .init(x: 40, y: 69), .init(x: 91, y: 90),
                   .init(x: 164, y: 64), .init(x: w, y: 70)], color: palette.teal.opacity(0.19))
            ridge([.init(x: 0, y: 89), .init(x: 59, y: 100), .init(x: 119, y: 86),
                   .init(x: 158, y: 91), .init(x: w, y: 80)], color: palette.teal.opacity(0.26))
        }
    }
}
