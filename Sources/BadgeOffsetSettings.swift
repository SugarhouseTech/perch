import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Apps Perch treats specially, one row each: ignore the app entirely, or
/// move its perch button, or show the button only once a window is perched.
/// Built-in rows (`BadgeOffsets.builtIn`) appear like any other.
struct BadgeOffsetSettings: View {

    let badgeControlsEnabled: Bool

    private struct ViewState {
        var settings: BadgeOffsets.SettingsSnapshot
        var orderedApps: [String]

        init() {
            let settings = BadgeOffsets.settingsSnapshot()
            self.settings = settings
            // Sorting can look up app names and icons, so keep it out of slider redraws.
            orderedApps = BadgeOffsetSettings.byName(settings.configuredApps)
        }
    }
    @State private var viewState = ViewState()
    private var settings: BadgeOffsets.SettingsSnapshot { viewState.settings }
    @AppStorage(BadgeSide.key) private var everyAppSide: BadgeSide = .default

    var body: some View {
        Group {
            Section {
                LabeledContent {
                    addMenu
                } label: {
                    Text("Change how Perch treats an app")
                }
            }
            // A group of its own for each app, as the pane is all apps.
            ForEach(viewState.orderedApps, id: \.self) { id in
                Section { row(id) }
            }
        }
        // Dragging a button saves its app's position while this is open.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            reload()
        }
    }

    private func row(_ id: String) -> some View {
        let app = Self.app(id)
        let isIgnored = settings.ignored.contains(id)
        let pausesPerch = settings.pauseApps.contains(id)
        let position = settings.offsets[id] ?? BadgeOffsets.starting(for: id, automatic: nil)
        // From the latest copy, not what this row was drawn with: the button
        // may have been dragged since (see the `onReceive` below).
        func change(_ edit: (inout BadgePosition) -> Void) {
            var changed = settings.offsets[id] ?? position
            edit(&changed)
            viewState.settings.offsets[id] = changed
            BadgeOffsets.set(changed, for: id)
        }
        // Each through the initialiser, which keeps it in range.
        let distance = Binding<Double>(
            get: { position.distance },
            set: { value in change { $0 = BadgePosition(anchor: $0.anchor, distance: value, top: $0.top) } })
        let anchor = Binding<BadgeAnchor>(
            get: { position.anchor },
            set: { value in change { $0 = BadgePosition(anchor: value, distance: $0.distance, top: $0.top) } })
        let placement = Binding<ButtonPlacement>(
            get: { BadgeOffsets.placement(for: id, offsets: settings.offsets, sides: settings.sides, everyApp: everyAppSide) },
            set: { BadgeOffsets.apply($0, for: id); reload() })
        let top = Binding<Double>(
            get: { position.top ?? BadgeOffsets.topRange.lowerBound },
            set: { value in change { $0 = BadgePosition(anchor: $0.anchor, distance: $0.distance, top: value) } })
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(nsImage: app.icon)
                    .frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                Text(app.name).fontWeight(.medium)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    BadgeOffsets.remove(id)
                    reload()
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .help("Forget this app's settings")
                .accessibilityLabel("Remove \(app.name)")
            }
            // Indented under the name, past the icon, as settings of this app.
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { isIgnored },
                    set: { BadgeOffsets.setIgnored($0, for: id); reload() }
                )) {
                    Text("Ignore this app")
                }
                Toggle(isOn: Binding(
                    get: { pausesPerch },
                    set: { BadgeOffsets.setPauseApp($0, for: id); reload() }
                )) {
                    Text("Pause Perch while this app is in front")
                }
                Group {
                    // Dragging the button in a window sets these; typed, for
                    // the same spot in several apps. In a grid, so the
                    // numbers line up whatever their labels' lengths.
                    Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 8) {
                        GridRow {
                            Text("Put the button")
                            Picker("", selection: placement) {
                                ForEach([BadgeSide.left, .right], id: \.self) { side in
                                    Text("Automatically, \(side.title.lowercased())").tag(ButtonPlacement.automatic(side))
                                }
                                Text("At a set position").tag(ButtonPlacement.custom)
                            }
                            .labelsHidden()
                            .fixedSize()
                            .gridCellColumns(2)
                            .accessibilityLabel("Put the \(app.name) button")
                        }
                        if settings.offsets[id] != nil {
                            GridRow {
                                Text("Button position")
                                Self.number(distance, fraction: position.anchor == .across,
                                            label: "\(app.name) button position")
                                Picker("", selection: anchor) {
                                    Text("pt from the left").tag(BadgeAnchor.left)
                                    Text("pt from the right").tag(BadgeAnchor.right)
                                    Text("% across").tag(BadgeAnchor.across)
                                }
                                .labelsHidden()
                                .fixedSize()
                                .accessibilityLabel("\(app.name) button position measured in")
                            }
                            if position.top != nil {
                                GridRow {
                                    Text("Button height")
                                    Self.number(top, fraction: false, label: "\(app.name) button height from the top")
                                    HStack(spacing: 6) {
                                        Text("pt from the top")
                                        Button("Automatic") { change { $0.top = nil } }
                                            .help("Line the button up with the window's own buttons")
                                    }
                                }
                            }
                        }
                    }
                    Toggle(isOn: Binding(
                        get: { settings.onlyWhenPinned.contains(id) },
                        set: { BadgeOffsets.setOnlyWhenPinned($0, for: id); reload() }
                    )) {
                        Text("Show the button only when window is perched")
                    }
                }
                .disabled(isIgnored || !badgeControlsEnabled)
            }
            .padding(.leading, 22)
        }
        .padding(.vertical, 2)
    }

    /// A number typed: whole points, or a percentage to a decimal place.
    /// Wide enough for four digits, so typing never moves what is beside it.
    private static func number(_ value: Binding<Double>, fraction: Bool, label: String) -> some View {
        TextField("", value: value, format: .number.precision(.fractionLength(fraction ? 0...1 : 0...0)))
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            // Inside a form, a field with a label, even an empty one, is laid
            // out as a row and sized to its text, ignoring the width.
            .labelsHidden()
            .frame(width: 60)
            .accessibilityLabel(label)
    }

    private func reload() {
        let updated = BadgeOffsets.settingsSnapshot()
        let membershipChanged = updated.configuredApps != settings.configuredApps
        viewState.settings = updated
        if membershipChanged {
            viewState.orderedApps = Self.byName(updated.configuredApps)
        }
    }

    private var addMenu: some View {
        Menu("Add an App") {
            let candidates = NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular
                    && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
                    && $0.bundleIdentifier.map { !settings.configuredApps.contains($0) } == true
            }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
            if candidates.isEmpty {
                Text("No other apps are running")
            }
            ForEach(candidates, id: \.processIdentifier) { running in
                Button {
                    guard let id = running.bundleIdentifier else { return }
                    if settings.offsets[id] == nil { BadgeOffsets.setStartingPosition(for: id) }
                    reload()
                } label: {
                    Label {
                        Text(running.localizedName ?? running.bundleIdentifier ?? "")
                    } icon: {
                        Image(nsImage: Self.small(running.icon))
                    }
                }
            }
        }
        .fixedSize()
    }

    // MARK: - Apps

    private struct App {
        let name: String
        let icon: NSImage
    }

    /// Looked up once each: the rows redraw on every step of a slider.
    private static var apps: [String: App] = [:]

    /// An app's name and icon, whether it is running or not.
    private static func app(_ id: String) -> App {
        if let known = apps[id] { return known }
        let found = lookUp(id)
        apps[id] = found
        return found
    }

    private static func lookUp(_ id: String) -> App {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            return App(name: running.localizedName ?? id, icon: small(running.icon))
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            let name = FileManager.default.displayName(atPath: url.path)
            return App(name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name,
                       icon: small(NSWorkspace.shared.icon(forFile: url.path)))
        }
        return App(name: id, icon: small(nil))
    }

    private static func small(_ icon: NSImage?) -> NSImage {
        let image = (icon ?? NSWorkspace.shared.icon(for: .application)).copy() as! NSImage
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    private static func byName(_ ids: Set<String>) -> [String] {
        ids.sorted { app($0).name.localizedStandardCompare(app($1).name) == .orderedAscending }
    }
}
