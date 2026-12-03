import AppKit
import SwiftUI

/// About Perch: who made it, which version this is, and the few places
/// someone opening it is usually looking for, all one click away.
enum AboutWindow {
    private static var window: NSWindow?

    static func show() {
        if let window {
            JorvikWindowHelper.showOnActiveSpace(window)
            window.makeFirstResponder(nil)
            return
        }
        let controller = NSHostingController(rootView: AboutView())
        let w = NSWindow(contentViewController: controller)
        w.title = "About Perch"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.setContentSize(controller.view.fittingSize)
        window = w
        JorvikWindowHelper.showOnActiveSpace(w)
        // AppKit would put keyboard focus, and a ring, on the first link.
        // Nothing here needs typing; Tab still reaches every link.
        w.makeFirstResponder(nil)
    }
}

private struct AboutView: View {
    #if PERCH_DIRECT
    // So the line below the name changes the moment a key is entered.
    @ObservedObject private var licensing = Licensing.shared
    #endif

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 20)
            links
                .padding(.bottom, 22)
            thanks
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(width: 340)
        .textSelection(.enabled)
        // Escape closes it, as people expect of a small window like this.
        .background {
            Button("") { NSApp.keyWindow?.close() }
                .keyboardShortcut(.cancelAction)
                .hidden()
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)
                .padding(.bottom, 4)
            Text("Perch")
                .font(.system(size: 26, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Keep any window in view.")
                .foregroundStyle(.secondary)
            VStack(spacing: 6) {
                Text("Version \(PerchInfo.version)")
                    .monospacedDigit()
                #if PERCH_DIRECT
                // Bought or not, and how long is left: what people check here
                // before writing in. Until it's bought, the way to buy is beside it.
                HStack(spacing: 10) {
                    Text(licensing.state.label)
                        .monospacedDigit()
                    if licensing.state != .licensed {
                        Button("Buy Perch") { licensing.openBuyPage() }
                            .controlSize(.small)
                    }
                }
                #endif
            }
            .foregroundStyle(.secondary)
            .fixedSize()
            .padding(.top, 4)
        }
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 10) {
            LinkRow(symbol: "globe", title: "sugarhouse.tech/products/perch") {
                NSWorkspace.shared.open(PerchInfo.website)
            }
            LinkRow(symbol: "envelope", title: PerchInfo.supportAddress) {
                NSWorkspace.shared.open(PerchInfo.supportMail)
            }
            .contextMenu {
                Button("Copy Address") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(PerchInfo.supportAddress, forType: .string)
                }
            }
            #if PERCH_DIRECT
            LinkRow(symbol: "key", title: "Your purchase and key") {
                Licensing.shared.openOrders()
            }
            #endif
            LinkRow(symbol: "chevron.left.forwardslash.chevron.right", title: "Source code, public domain") {
                NSWorkspace.shared.open(PerchInfo.source)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var thanks: some View {
        VStack(spacing: 6) {
            Text("With thanks")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            Text(PerchInfo.thanksText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Button("WindowPin on GitHub") { NSWorkspace.shared.open(PerchInfo.windowPin) }
                .buttonStyle(.link)
                .font(.callout)
        }
    }
}

/// One line in the list of places to go: an icon and a link.
private struct LinkRow: View {
    let symbol: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .frame(width: 18)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.link)
    }
}
