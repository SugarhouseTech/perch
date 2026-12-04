#if PERCH_MAS
import Carbon.HIToolbox
import Foundation

/// The global shortcut for the store build, registered with Carbon.
///
/// The full build watches every key press through an event tap, which needs
/// Accessibility; the sandbox does not allow that. A Carbon hotkey needs no
/// permission at all: the system matches the shortcut and tells Perch, and
/// takes the key press from the focused app. It sees keys after rewriters
/// such as Karabiner-Elements, so a Hyper shortcut still works. It keeps the
/// event tap's interface, so the app delegate drives either the same way.
final class HotkeyTap {

    static let shared = HotkeyTap()

    /// Run when the shortcut is pressed.
    var action: (@MainActor () -> Void)?

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    var binding = HotkeyBinding(keyCode: 35, modifiers: [.maskCommand, .maskControl]) {
        didSet { if binding != oldValue, isInstalled { register() } }
    }

    /// While suspended the shortcut is not registered, so the shortcut
    /// recorder sees the key press instead of the system taking it.
    var isSuspended = false {
        didSet { if isSuspended != oldValue, isInstalled { register() } }
    }

    private(set) var isInstalled = false

    /// A registered hotkey does not stop working the way a tap can.
    var isHealthy: Bool { isInstalled }

    func install() -> Bool {
        if isInstalled { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            // Carbon delivers hotkey events on the main thread.
            MainActor.assumeIsolated { HotkeyTap.shared.action?() }
            return noErr
        }, 1, &spec, nil, &handler)
        guard status == noErr else {
            wplog("hotkey: InstallEventHandler failed (\(status))")
            return false
        }
        isInstalled = true
        register()
        return true
    }

    func uninstall() {
        unregister()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        isInstalled = false
    }

    /// Register the current binding, replacing any earlier one. A cleared
    /// shortcut, or one taken by another app, leaves nothing registered.
    private func register() {
        unregister()
        guard binding.isSet, !isSuspended else { return }
        let id = EventHotKeyID(signature: OSType(0x5052_4348), id: 1) // "PRCH"
        let status = RegisterEventHotKey(UInt32(binding.keyCode), binding.carbonModifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            wplog("hotkey: RegisterEventHotKey failed (\(status)); the shortcut may belong to another app")
        }
    }

    private func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }
}
#endif
