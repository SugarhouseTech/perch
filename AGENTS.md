# Working on Perch

Perch is a macOS menu bar app that keeps a live copy of another app's
window floating above everything else. It is built with SwiftPM, and the
README covers what it does for users.

Perch is its own app, published by Sugarhouse Tech (`tech.sugarhouse.Perch`).
It began as a fork of WindowPin by Jorvik Software, released into the public
domain, and has gone its own way since; nothing here goes back upstream. The
README's Credits and the About window thank the original; keep that.

Users perch and unperch windows. Say perch, perched and unperch in anything
a user reads (menus, Settings, the setup window, the README). The code keeps
"pin" for the mechanism (`PinPolicy`, `PinnedWindowTracker`), which is fine.

## Build and test

- `make test` runs the unit tests. Use `PERCH_DIRECT=1 swift test` to
  compile and test with the direct-download features enabled.
- `make app` builds an app in `.build/local` (signed ad hoc by default), `make run` opens
  it, and `make install` puts it in `/Applications`.
- Try real behaviour in the installed app, which is the one holding the
  Accessibility and Screen Recording grants. An ad hoc rebuild loses them;
  a Developer ID set in `local.mk` keeps them (see [Building](docs/guide.md#building)).
- `PERCH_DIRECT=1` enables Sparkle, the trial and licensing for the download
  sold at sugarhouse.tech. The release scripts live outside this repo. They
  embed Sparkle and configure the update feed before signing, notarising and
  publishing the app. Standard source builds stay free and update manually.
- `PERCH_MAS=1` builds the sandboxed Mac App Store variant (`make mas-test`,
  `make mas-app`, `make mas-pkg`); see [docs/app-store.md](docs/app-store.md).
- `Sources/Edition.swift` names the three builds (source, direct, store) and
  holds every decision that differs between them; a place that differs asks
  `Edition.current` rather than a compile flag, unless the code it needs is
  compiled out. `make test-all` tests all three. Run it for a change that
  touches Accessibility, the hotkey, event forwarding, licensing, updates or
  anything a build shows differently.
- The debug log is turned on with
  `defaults write tech.sugarhouse.Perch debugLogging -bool true` and written to
  `~/Library/Logs/Perch/perch.log`.
- `defaults write tech.sugarhouse.Perch windowSurvey -bool true` records each newly
  focused window's kind (role, size, level; no titles) to
  `~/Library/Logs/Perch/window-survey.tsv`, for deciding which windows
  should never get a pin button.
- `defaults write tech.sugarhouse.Perch titleBarPixels -string shadow` makes
  the full build also look at each window's title bar, as the store build
  does, and log both answers (app, spots, no titles) to
  `~/Library/Logs/Perch/titlebar-compare.tsv`. `fallback` also places the
  button by the look where Accessibility found no control or no spot, or
  put it on something drawn; `off` (the default) does neither.

## Where logic lives, and how it is tested

The app spends its time between AppKit, the Accessibility API and
ScreenCaptureKit, none of which can run in a unit test. So every decision worth
testing is a pure function or a small value type, outside the classes that
talk to the system. The classes gather inputs, call the function and apply the
answer.

| Decides | Applies it |
|---|---|
| `OverlayGeometry`: what a pin shows, where its panel goes, crops (cropping is off: `WindowOverlay.croppingEnabled`) | `WindowOverlay` |
| `StreamLifecycle`: when a pin's stream runs, retries | `WindowOverlay` |
| `PinPolicy`: unpinning closed windows, layering on app switch | `PinnedWindowTracker` |
| `BadgeSchedule`, `BadgeOffsets`, `TitleBarSlotFinder.merge`: pin button timing and placement | `PinBadges`, `TitleBarSlot` |
| `BadgeOffsets.placement`: automatic from which end, or a set position, per app | the button's menu (`PinBadges`), `BadgeOffsetSettings` |
| `EventMapping`, `ScrollMath`: events and scrolling sent to a pinned window | `EventForwarder`, `AXScroller` |
| `LicensePolicy`: the trial, and reading Polar's answer to a key | `Licensing` |
| `AutomaticInstall`: when a staged update can restart Perch | `Updater` |

`Sources/JorvikKit` is shared code from the original app (permissions, launch
at login, the menu bar icon).

- Write new tests with Swift Testing (`import Testing`, `@Suite`, `@Test`).
  They run in parallel by default, so no test may share mutable state. Use
  `arguments:` for tables of cases, and seeded random inputs
  (`SeededGenerator`) for model tests of anything that runs on its own.
- A test never touches real windows, Accessibility, screen capture,
  `UserDefaults.standard` (use a named suite and remove it), or the clock.
  Time is a parameter: pass `now` in.
- UI and system integration get a handful of manual checks, not the bulk of
  the suite.

## Threads

The package builds in Swift 6 language mode, with the features Swift 7 turns
on (see `Package.swift`), so the compiler checks which thread owns what.

- The app target runs on the main actor by default. The pure logic above is
  marked `nonisolated`, which is what lets tests and other queues call it.
  A new decision type gets `nonisolated` too.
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

## Quiet by default

Perch runs all day. Nothing may poll while nothing is happening, and every
retry, recheck or restart needs a limit. When adding one, add a test that
bounds how often it can fire.

## Icons

The robin icons and how to change or regenerate them are in
`docs/branding/README.md`; the `icon-images` skill covers a round of image
generation.

## Style

- Comments say why, in plain sentences, for a reader without this context.
- Commit messages describe the change for someone reading the history.
