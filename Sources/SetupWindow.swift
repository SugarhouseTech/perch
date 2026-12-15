import AppKit
import SwiftUI

/// The window that walks through the two permissions Perch needs, and
/// shows each one turn green as it is granted.
///
/// It is shown the first time Perch runs, at every launch while either
/// permission is missing, and when a pin is refused for want of Screen
/// Recording. Before this, a refused pin opened System Settings every time,
/// and nothing in Perch said which of the two was missing or that one of
/// them can need a restart to take effect.
enum SetupWindow {

    private(set) static var window: NSWindow?
    private static let shownKey = "didShowSetup"

    static var isFirstLaunch: Bool { !UserDefaults.standard.bool(forKey: shownKey) }

    /// The store build never uses Accessibility, so never waits for it.
    static var isAccessibilityGranted: Bool { !Edition.current.usesAccessibility || AXIsProcessTrusted() }
    static var isScreenRecordingGranted: Bool { PerchPermissionActions.allowsCapture }
    static var isMissingPermission: Bool { !isAccessibilityGranted || !isScreenRecordingGranted }

    /// Whether to show the window as Perch starts: on its first run, as a
    /// welcome, and afterwards only while something is missing.
    static var shouldShowAtLaunch: Bool {
        isMissingPermission || isFirstLaunch
    }

    /// - Parameters:
    ///   - shortcut: the current shortcut, for the closing line.
    ///   - activate: bring Perch to the front with it. False at launch,
    ///     so it comes up without taking the keyboard from what the user was doing.
    static func show(shortcut: String, activate: Bool = true) {
        UserDefaults.standard.set(true, forKey: shownKey)
        if let window {
            JorvikWindowHelper.showOnActiveSpace(window, activate: activate)
            return
        }
        let controller = NSHostingController(rootView: SetupView(shortcut: shortcut) {
            SetupWindow.window?.close()
        })
        let w = NSWindow(contentViewController: controller)
        w.title = "Perch Setup"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.setContentSize(controller.view.fittingSize)
        window = w
        JorvikWindowHelper.showOnActiveSpace(w, activate: activate)
    }

    private static var restarting = false

    /// Some Screen Recording changes only take effect in a fresh process.
    static func relaunch() {
        guard !restarting else { return }
        restarting = true
        if Edition.current == .store {
            // A sandboxed app cannot run a shell; Launch Services starts the second copy.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, error in
                let launched = app != nil && error == nil
                DispatchQueue.main.async {
                    if launched { NSApp.terminate(nil) } else { restartFailed() }
                }
            }
            return
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        // The path is passed as an argument, not pasted into the command.
        task.arguments = ["-c", "sleep 0.5; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            restartFailed()
        }
    }

    private static func restartFailed() {
        restarting = false
        let alert = NSAlert()
        alert.messageText = "Perch couldn’t restart"
        alert.informativeText = "Quit Perch from its menu, then open it again from Finder."
        alert.runModal()
    }
}

private struct SetupView: View {
    let shortcut: String
    let close: () -> Void

    @StateObject private var accessibility = JorvikPermissionWatcher.accessibility()
    @StateObject private var screenRecording = JorvikPermissionWatcher(check: { SetupWindow.isScreenRecordingGranted })

    // Whether each has been asked for before, on this Mac. macOS shows its own
    // prompt once; after that the only way to grant is in System Settings, so
    // the button takes the user there instead of appearing to do nothing.
    @AppStorage(PerchPermissionActions.askedAccessibilityKey) private var askedAccessibility = false
    @AppStorage(PerchPermissionActions.askedScreenRecordingKey) private var askedScreenRecording = false
    @AppStorage(PerchPermissionActions.capturedKey) private var hasCaptured = false

    @State private var showingRepair = false

    private var recovering: Bool { hasCaptured && !screenRecording.isGranted }

    private var allGranted: Bool {
        (!Edition.current.usesAccessibility || accessibility.isGranted) && screenRecording.isGranted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(allGranted ? "Perch is ready" : recovering ? "Restore Screen Recording" : "Set up Perch")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(allGranted ? "Perch a window, then switch apps to see its live copy." : recovering
                         ? "Perch could show your windows before, but macOS is blocking access now."
                         : "Allow access below to keep a live copy of a window on top.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if Edition.current.usesAccessibility {
            PermissionRow(
                symbol: "keyboard",
                title: "Accessibility",
                reason: "To identify the window you’re using, show perch buttons, handle your shortcut, and bring a window forward.",
                granted: accessibility.isGranted,
                buttonTitle: PerchPermissionActions.buttonTitle(hasAsked: askedAccessibility),
                action: PerchPermissionActions.requestAccessibility
            )
            }

            PermissionRow(
                symbol: "rectangle.dashed.badge.record",
                title: "Screen Recording",
                reason: Edition.current.usesAccessibility
                    ? "A perched window is a live picture of the real one. Perch films only the windows you perch, only while they are showing, and nothing is saved or sent anywhere."
                    // Without Accessibility, the store build sees where a
                    // title bar's buttons are by looking (`TitleBarLook`).
                    : "A perched window is a live picture of the real one. Perch films only the windows you perch, while they are showing, and glances at the top of the window you’re using to place its perch button. Nothing is saved or sent anywhere.",
                granted: screenRecording.isGranted,
                buttonTitle: PerchPermissionActions.buttonTitle(hasAsked: askedScreenRecording || hasCaptured),
                action: PerchPermissionActions.requestScreenRecording,
                note: !screenRecording.isGranted
                    ? ("Already switched it on?", "Troubleshoot…", { showingRepair = true })
                    : nil
            )
            // The window is kept, not released, when closed, so without this
            // the two watchers would go on checking once a second for good.
            .jorvikPollsWhileVisible(accessibility, screenRecording)

            Divider()

            HStack(alignment: .center) {
                if allGranted {
                    Text(shortcut == "Not set"
                         ? "Click the perch button in a window's title bar to keep it on top."
                         : "Press \(shortcut), or click the perch button in a window's title bar, to keep that window on top.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Choose Finish Setting Up from the Perch menu to return here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 16)
                Button(allGranted ? "Done" : "Later", action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
        .textSelection(.enabled)
        .sheet(isPresented: $showingRepair) {
            ScreenRecordingRepair(granted: screenRecording.isGranted)
        }
        .onExitCommand(perform: close)
    }
}

struct ScreenRecordingRepair: View {
    let granted: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(granted ? "Screen Recording is allowed" : "If Screen Recording is already on")
                .font(.title2.bold())
            if granted {
                Text("Perch a window and switch to another app to check that the live copy appears.")
            } else {
                Text("1. Restart Perch once to let macOS apply the change. This closes any perched copies.")
                Button("Restart Perch", action: SetupWindow.relaunch)
                Divider()
                Text("2. Still blocked? Open Screen & System Audio Recording. If there are several copies of Perch, check which one you’re running before removing anything.")
                Text(Bundle.main.bundleURL.path).font(.callout.monospaced())
                HStack {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }
                    Button("Open System Settings") {
                        JorvikPermissionWatcher.openSettings(pane: .screenRecording)
                    }
                }
                Text("3. Select this copy in the screen recording list and click −. Click + to add it again, switch it on, then choose Quit & Reopen if asked.")
            }
            HStack {
                Spacer()
                Button(granted ? "Done" : "Back") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 480)
        .onExitCommand { dismiss() }
    }
}

private struct PermissionRow: View {
    let symbol: String
    let title: String
    let reason: String
    let granted: Bool
    let buttonTitle: String
    let action: () -> Void
    /// A line under the row with a button of its own: text, button title, action.
    var note: (String, String, () -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .frame(width: 30)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                // The text takes all the width the status or button leaves.
                // With a spacer beside it the two shared the row, and the
                // text wrapped well short of the room it had.
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(reason)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if granted {
                    // Only the tick is green. Green text is too faint to
                    // read on a light window.
                    Label {
                        Text("Allowed")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .font(.callout.weight(.medium))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(title): allowed")
                } else {
                    Button(buttonTitle, action: action)
                        // "Allow…" alone says nothing out of the row's context.
                        .accessibilityLabel("\(buttonTitle.replacingOccurrences(of: "\u{2026}", with: "")), for \(title)")
                }
            }
            if let note {
                HStack(spacing: 10) {
                    Text(note.0)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button(note.1, action: note.2)
                        .controlSize(.small)
                }
                .padding(.leading, 42)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
        // An edge as well as a tint, so the rows still read as rows with
        // Increase Contrast on.
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .contain)
    }
}
