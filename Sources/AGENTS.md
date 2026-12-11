# Threads in Sources

The package builds in Swift 6 language mode, with the features Swift 7 turns
on (see the root `Package.swift`), so the compiler checks which thread owns what.

- The app target runs on the main actor by default. The decision types in
  the root guide are marked `nonisolated`, which is what lets tests and other
  queues call them. A new decision type gets `nonisolated` too.
- `HotkeyTap` protects its state with a lock. `AXScroller` uses a serial
  queue because Accessibility calls block. `WindowOverlay` receives
  ScreenCaptureKit frames on its sample queue, and diagnostic files are
  written on a separate serial queue. Keep main actor state on the main actor.
- Observe notifications and run timers with `observeOnMain` and `Timer.onMain`
  (`Sources/MainThread.swift`), not the closure APIs.
- A main actor class's deinit can run on any thread, so cleanup goes in an
  explicit teardown (`WindowOverlay.hideOverlay()`), not in deinit.
- `nonisolated(unsafe)` and `@unchecked Sendable` each need a comment saying
  what makes them safe.
