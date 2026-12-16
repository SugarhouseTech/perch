import AppKit

/// The command can only arm a menu bar item. The user chooses when to show
/// the window and perches it by hand. No shortcut can land in another app.
@main @MainActor
final class Storm: NSObject {
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var frame = 0

    static func main() {
        let app = NSApplication.shared
        guard app.setActivationPolicy(.accessory) else { exit(1) }
        let storm = Storm()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        storm.item = item
        item.button?.title = "Perch Test"
        item.button?.target = storm
        item.button?.action = #selector(showWindow)
        // An unattended request expires without ever opening a window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            if storm.window == nil { exit(2) }
        }
        withExtendedLifetime(storm) { app.run() }
    }

    @objc private func showWindow() {
        guard window == nil, let item, NSApp.currentEvent?.type == .leftMouseUp else { return }
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 240),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window = panel
        panel.isReleasedWhenClosed = false
        panel.title = "Perch this window, then start the test"
        let start = NSButton(title: "Start One-Minute Resize Test", target: self, action: #selector(begin(_:)))
        start.sizeToFit()
        start.setFrameOrigin(NSPoint(x: 40, y: 100))
        panel.contentView?.addSubview(start)
        panel.center()
        panel.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            if self.frame == 0 { exit(2) }
        }
    }

    @objc private func begin(_ sender: NSButton) {
        guard let window, sender.isEnabled else { return }
        sender.isEnabled = false
        print("Resize test started for window \(window.windowNumber)")
        let timer = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(resize),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
    }

    @objc private func resize() {
        guard let window, window.isVisible else { exit(2) }
        frame += 1
        let step = frame % 180
        window.setContentSize(NSSize(width: 520 + 2 * min(step, 180 - step), height: 240))
        if step == 0 { Thread.sleep(forTimeInterval: 3) }
    }
}
