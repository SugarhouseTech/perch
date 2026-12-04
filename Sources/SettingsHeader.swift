import AppKit
import SwiftUI

/// The top of Settings, above every pane: which app and version this is,
/// whose licence it runs under, and where to get help or manage the licence.
/// What people look for before writing in, always in view.
struct SettingsHeader: View {
    #if PERCH_DIRECT
    @ObservedObject private var licensing = Licensing.shared
    #endif
    @State private var copied = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Perch")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Version \(PerchInfo.version)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                licence
            }
            Spacer(minLength: 12)
            links
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .textSelection(.enabled)
        #if PERCH_DIRECT
        .onAppear { licensing.lookUpEmailIfMissing() }
        #endif
    }

    /// Whose licence, with thanks; or the trial, with the way to buy beside it.
    @ViewBuilder private var licence: some View {
        #if PERCH_DIRECT
        switch licensing.state {
        case .licensed:
            Text(Self.thanks(email: licensing.email))
                .foregroundStyle(.secondary)
        case .trial, .expired:
            HStack(spacing: 8) {
                Text(licensing.state.label)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button("Buy Perch") { licensing.openBuyPage() }
                    .controlSize(.small)
                Button("Enter Key\u{2026}") { LicenseWindow.show() }
                    .controlSize(.small)
            }
        }
        #elseif PERCH_MAS
        // Bought from the App Store, which also forbids pointing anywhere
        // else to pay (guideline 3.1.1).
        Text("Thank you for supporting Perch!")
            .foregroundStyle(.secondary)
        #else
        // A build from source has no licence of its own: point to the one
        // that pays for Perch. Only this build links the page that sells it.
        HStack(spacing: 8) {
            Text("Like Perch? Buy a license to support it.")
                .foregroundStyle(.secondary)
            Button("Buy Perch") { NSWorkspace.shared.open(PerchInfo.website) }
                .controlSize(.small)
        }
        #endif
    }

    nonisolated static func thanks(email: String?) -> String {
        guard let email, !email.isEmpty else { return "Licensed. Thank you for supporting Perch!" }
        return "Licensed to \(email). Thank you for supporting Perch!"
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(Edition.current.helpLink.title) { NSWorkspace.shared.open(Edition.current.helpLink.url) }
                .buttonStyle(.link)
            #if PERCH_DIRECT
            Button("Manage License") { licensing.openOrders() }
                .buttonStyle(.link)
            #endif
            Button("Source on GitHub") { NSWorkspace.shared.open(PerchInfo.source) }
                .buttonStyle(.link)
            HStack(spacing: 4) {
                Button(PerchInfo.supportAddress) { NSWorkspace.shared.open(PerchInfo.supportMail) }
                    .buttonStyle(.link)
                    .help("Write to support")
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(PerchInfo.supportAddress, forType: .string)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .frame(width: 14)
                }
                .buttonStyle(.borderless)
                .help("Copy the support address")
                .accessibilityLabel(copied ? "Copied" : "Copy the support address")
            }
        }
        .font(.callout)
    }
}
