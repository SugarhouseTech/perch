import SwiftUI

struct PerchSettingsContent: View {
    let tracker: PinnedWindowTracker
    let delegate: AppDelegate
    @Environment(\.colorScheme) private var scheme
    private var palette: SettingsPalette { SettingsPalette(scheme) }

    // @AppStorage (not computed Bindings) so SwiftUI's selection state stays in
    // sync with the store — a computed Binding here goes stale after the first
    // change and silently swallows every second interaction.
    // The default is the overlay's own, which is off on macOS 27 and later. A
    // literal `true` here drew the switch as on while nothing was stored and
    // the overlay was treating it as off.
    @AppStorage("forwardEvents") private var forwardEvents: Bool = WindowOverlay.forwardEvents
    @AppStorage("pinToAllSpaces") private var pinToAllSpaces: Bool = false
    @AppStorage(UnpinBehavior.key) private var unpinBehavior: UnpinBehavior = .default
    @AppStorage(PinBadgeController.pinnedKey) private var badgePinned: Bool = true
    @AppStorage(PinBadgeController.focusedKey) private var badgeFocused: Bool = true
    @AppStorage(BadgeAppearance.colorKey) private var badgeColor = BadgeAppearance.default.color
    @AppStorage(BadgeAppearance.fadeKey) private var fadeInactive = BadgeAppearance.default.fadeInactive
    @AppStorage(BadgeSide.key) private var badgeSide: BadgeSide = .default
    @AppStorage(PerchPermissionActions.askedAccessibilityKey) private var askedAccessibility = false
    @AppStorage(PerchPermissionActions.askedScreenRecordingKey) private var askedScreenRecording = false
    @AppStorage(PerchPermissionActions.capturedKey) private var hasCaptured = false
    @State private var showingRepair = false
    @AppStorage(SettingsPane.key) private var pane: SettingsPane = .general

    /// Both kept current by JorvikKit — see `JorvikPermissionWatcher`. These two rows used
    /// to be read inline in `body`, so nothing ever caused them to re-render and granting
    /// either permission left the row still asking for it.
    @StateObject private var accessibility = JorvikPermissionWatcher.accessibility()
    @StateObject private var screenRecording = JorvikPermissionWatcher(check: { SetupWindow.isScreenRecordingGranted })

    /// The interaction switch says what it does on this Mac. It does less
    /// on macOS 27: a click can no longer be sent into another app's window
    /// there (see `WindowOverlay.forwardEvents`), so only scrolling is
    /// passed on.
    private static var interactionTitle: String {
        if #available(macOS 27, *) { return "Scroll a perched window without switching to it" }
        return "Click and scroll a perched window without switching to it"
    }

    /// Only the tick is green: green text is too faint to read on a light window.
    fileprivate static var grantedLabel: some View {
        Label {
            Text("Granted")
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
    }

    /// Panes in a sidebar, as in System Settings, so the window stays a
    /// settled size however many apps have settings of their own: one long
    /// form had grown taller than the screen.
    var body: some View {
        VStack(spacing: 0) {
            SettingsHeader()
                .background(LinearGradient(colors: [palette.sunrise, palette.paper, palette.mist],
                                           startPoint: .leading, endPoint: .trailing))
            Divider()
            panes
        }
        // A settled size, as System Settings keeps: a long pane scrolls
        // inside it. Smaller on a display without room for it.
        .frame(minWidth: 560, idealWidth: 760, maxWidth: .infinity,
               minHeight: 380, idealHeight: 620, maxHeight: .infinity)
        .tint(palette.teal)
        .background(palette.paper)
        // The Settings window is cached, so these watchers would otherwise poll
        // for the life of the app once Settings had been opened. On the whole
        // window, not the pane showing them, which may never be opened.
        .jorvikPollsWhileVisible(accessibility, screenRecording)
        .sheet(isPresented: $showingRepair) {
            ScreenRecordingRepair(granted: screenRecording.isGranted)
        }
    }

    private var panes: some View {
        HStack(spacing: 0) {
            SettingsSidebar(pane: $pane, palette: palette)
            Divider()
            Form {
                switch pane {
                case .general: general
                case .behavior: behavior
                case .apps: BadgeOffsetSettings(badgeControlsEnabled: badgePinned || badgeFocused)
                #if PERCH_DIRECT
                case .license:
                    LicenseSettingsSection()
                    UpdateSettingsSection()
                #endif
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .id(pane)
            // Every label and description can be selected and copied.
            .textSelection(.enabled)
        }
    }

    @ViewBuilder private var behavior: some View {
        Section("Perching") {
            JorvikShortcutRecorder(
                label: "Perch or unperch the window you're using",
                keyCode: Binding(
                    get: { delegate.shortcutKeyCode },
                    set: { delegate.shortcutKeyCode = $0 }
                ),
                modifiers: Binding(
                    get: { delegate.shortcutModifiers },
                    set: { delegate.shortcutModifiers = $0 }
                ),
                displayString: { delegate.shortcutDisplayString() },
                onChanged: { delegate.saveShortcutAndUpdateTap() },
                onClear: {
                    // Pinning stays available from the menu, which falls back
                    // to the last foreign window, so clearing costs nothing but
                    // the shortcut itself.
                    delegate.shortcutKeyCode = 0
                    delegate.shortcutModifiers = []
                    delegate.saveShortcutAndUpdateTap()
                },
                onRecordingChanged: { delegate.setHotkeySuspended($0) }
            )
            Picker(selection: $unpinBehavior) {
                ForEach(UnpinBehavior.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Text("When you unperch a window")
            }
        }

        Section("Title Bar Buttons") {
            BadgePreview(appearance: BadgeAppearance(color: badgeColor, fadeInactive: fadeInactive),
                         side: badgeSide, showFlying: badgeFocused, showPerched: badgePinned)
            Toggle("Show a perch button in the title bar of the window you're using", isOn: $badgeFocused)
            Toggle("Show an unperch button on perched windows", isOn: $badgePinned)
            Picker(selection: $badgeSide) {
                ForEach(BadgeSide.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Text("Put perch buttons in the title bar")
            }
            .disabled(!badgeFocused && !badgePinned)
            Toggle("Show buttons in color", isOn: $badgeColor)
                .disabled(!badgeFocused && !badgePinned)
            Toggle("Fade to gray when the perched window is inactive", isOn: $fadeInactive)
                .disabled(!badgeColor || !badgePinned)
        }

        // The frame rate is not offered here: a perched window redraws only
        // when its window changes, so the default costs nothing for ordinary
        // windows, and nobody could tell what to set it to. It is still a
        // defaults setting, `captureRate` (see the README).
        Section("Perched Windows") {
            // The store build cannot send anything on to the real window
            // (see `Edition.forwardsEvents`): a click always opens it.
            if Edition.current.forwardsEvents {
            Toggle(isOn: $forwardEvents) {
                Text(Self.interactionTitle)
                if #available(macOS 27, *) {
                    Text("Vertical scrolling in apps that support it through Accessibility.")
                        .font(.settingsHelp)
                }
            }
            // The title alone as the label, and the help line as the hint,
            // so VoiceOver reads both, in that order.
            .accessibilityLabel(Self.interactionTitle)
            .accessibilityHint("Vertical scrolling in apps that support it through Accessibility.")
            }

            Toggle("Show perched windows on every desktop", isOn: $pinToAllSpaces)
            .onChange(of: pinToAllSpaces) { _, _ in
                tracker.updateAllSpaces()
            }
        }
    }

    @ViewBuilder private var general: some View {
        Section("General") {
            JorvikLaunchAtLoginToggle()
            MenuBarVisibilitySettings()
            MenuBarPillToggle { delegate.updateIcon() }
        }

        Section("Permissions") {
            if Edition.current.usesAccessibility {
            PermissionRow(title: "Accessibility",
                          help: "Perch needs to identify windows, scroll, and bring windows forward.",
                          granted: accessibility.isGranted) {
                Button(PerchPermissionActions.buttonTitle(hasAsked: askedAccessibility),
                       action: PerchPermissionActions.requestAccessibility)
            }
            }

            PermissionRow(title: "Screen Recording",
                          help: "Perch needs to see window contents to keep it on top.",
                          granted: screenRecording.isGranted) {
                VStack(alignment: .trailing) {
                    Button(PerchPermissionActions.buttonTitle(hasAsked: askedScreenRecording || hasCaptured),
                           action: PerchPermissionActions.requestScreenRecording)
                    Button("Troubleshoot…") { showingRepair = true }
                }
            }
        }
    }
}

/// The panes of Settings, the last one chosen kept for next time.
enum SettingsPane: String, CaseIterable {
    case general
    case behavior
    case apps
    #if PERCH_DIRECT
    case license
    #endif

    static let key = "settingsPane"

    var title: String {
        switch self {
        case .general: "General"
        case .behavior: "Behavior"
        case .apps: "Custom App Rules"
        #if PERCH_DIRECT
        case .license: "License & Updates"
        #endif
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .behavior: "slider.horizontal.3"
        case .apps: "square.grid.2x2.fill"
        #if PERCH_DIRECT
        case .license: "key.fill"
        #endif
        }
    }
}

#if PERCH_DIRECT
/// Update controls for the direct download. Source builds do not include Sparkle.
private struct UpdateSettingsSection: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        Section("Updates") {
            Toggle("Install updates automatically", isOn: Binding(
                get: { updater.automaticallyInstallsUpdates },
                set: { updater.automaticallyInstallsUpdates = $0 }
            ))

            Button("Check for Updates", action: Updater.checkForUpdates)
                .disabled(!updater.canCheckForUpdates)
            if updater.isWaitingForUnperch {
                Text("An update is ready. Perch will restart when you unperch your last window.")
                    .font(.settingsHelp)
            }
        }
    }
}
#endif

/// A permission in Settings: what it is, why Perch needs it, and either
/// "Granted" or the button that asks for it. A plain row, because
/// LabeledContent names its button after the row, so VoiceOver read
/// "Accessibility" for the button that grants it.
private struct PermissionRow<Action: View>: View {
    let title: String
    let help: String
    let granted: Bool
    @ViewBuilder let action: Action

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(help).font(.settingsHelp)
            }
            Spacer()
            if granted { PerchSettingsContent.grantedLabel } else { action }
        }
    }
}
