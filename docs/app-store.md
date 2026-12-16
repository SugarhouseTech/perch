# The Mac App Store build

`PERCH_MAS=1` builds Perch for the Mac App Store. It is the same source as the
full app, with the differences below decided in one place,
`Sources/Edition.swift`, and in a few `#if PERCH_MAS` blocks.

## Why it differs

The store requires the App Sandbox. Inside it, the APIs that the Accessibility
permission gates do not work: `AXIsProcessTrusted()` stays false whatever
System Settings says. Apple's DTS has said so several times, most plainly in
[thread 820594](https://developer.apple.com/forums/thread/820594) (March 2026).
The same thread says the PostEvent and ListenEvent permissions *do* work in
the sandbox. Screen Recording and ScreenCaptureKit work too.

Perch's full build uses Accessibility to find the focused window, to place the
perch button clear of toolbar controls and titles, to follow windows moved from the
keyboard, to raise one particular window, to scroll a perched window on
macOS 27, and for its hotkey's event tap. It also calls one private function,
`_AXUIElementGetWindow`, which App Review rejects.

## What the store build does instead

| Full build | Store build |
|---|---|
| Focused window, asked through Accessibility | The front ordinary window of the front app, from the window list (`WindowDetector.frontmostWindow`) |
| Perch button placed clear of toolbar controls and titles, by asking the app | The same search over the edges in a capture of the window's top strip (`TitleBarPixels`, `TitleBarLook`). If capture fails, keep the previous position or use the preferred side (`TitleBarSlotFinder.failedLook`) |
| Button placed again when the window's title changes, as soon as it settles | At the next click or app switch |
| Button follows a window moved from the keyboard | Follows mouse drags, clicks and app switches |
| Event tap hotkey (Accessibility) | Carbon `RegisterEventHotKey` (no permission), `HotkeyCarbon.swift` |
| Clicking a perched window raises that window | Brings its app forward, which shows the app's front window |
| Click or scroll without switching apps | No event forwarding. Click to bring the app forward and scroll in the original window |
| Opens at login after first launch | Only when the user turns it on in Settings (guideline 2.4.5(iii)) |
| Asks for Accessibility and Screen Recording | Asks for Screen Recording only |
| Restart through `/bin/sh` | Restart through Launch Services |
| `_AXUIElementGetWindow` | Compiled out; `make mas-app` refuses a binary that links it |

Everything else is shared: perching, the live picture, layering, unperching
closed windows, every-desktop, ignored and paused apps, Settings, the menu.
Sparkle and licensing are absent, as in any build without `PERCH_DIRECT`.

## Building and trying it

- `make mas-test` runs the unit tests with `PERCH_MAS=1`. `make mas-check`
  assembles the store's own bundle, signed ad hoc, and checks it is sandboxed
  and free of the private call; `make release-check` runs it after all three
  test suites, and perch-operations runs that before every release.
- The build number (`CFBundleVersion`) is the commit count on `main`, as for
  the direct download, so each upload's is larger than the last.
- `make mas-app` builds a universal, sandboxed `.build/mas/Perch-MAS.app`
  under the identifier `tech.sugarhouse.Perch.sandboxed`, so its name, its
  container and its Screen Recording grant stay apart from an installed Perch.
  `make mas-run` opens it from the build folder; `make mas-install` puts it
  in `/Applications/Perch-MAS.app`. `make mas-pkg` builds the store's copy as Perch.
- Sign it with a Developer ID (`LOCAL_SIGN_ID` in `local.mk`). An ad hoc
  signature changes with every build, and macOS then never matches the
  Screen Recording grant to the new copy. `local.mk` is not in git, so a new
  worktree needs it linked or copied in.
- Its preferences and log live in the container:
  `defaults write tech.sugarhouse.Perch.sandboxed debugLogging -bool true`,
  then read
  `~/Library/Containers/tech.sugarhouse.Perch.sandboxed/Data/Library/Logs/Perch/perch.log`.
- Quit the installed Perch while trying the hotkey: both want ⌃⌘P.

## Submitting

1. In App Store Connect, register the app with an identifier (the default,
   `MAS_BUNDLE_ID`, is `tech.sugarhouse.Perch`, shared with the direct
   download) and create a Mac App Store provisioning profile for it.
2. Set `MAS_TEAM_ID`, `MAS_APP_SIGN_ID` ("Apple Distribution: …"),
   `MAS_PKG_SIGN_ID` ("3rd Party Mac Developer Installer: …") and
   `MAS_PROFILE` in `local.mk`.
3. `make mas-pkg` writes `.build/mas/Perch.pkg`. Validate and upload it with
   Transporter or `xcrun altool`.

## Review risks

- **Screen Recording.** Reviewers ask why. The answer: a perched window is a
  live picture of a window the user chose, shown only while it is perched,
  never saved or sent. The setup window says the same. The store build also
  checks the top strip of a window to keep the perch button clear of its
  title and controls. It can check a new window up to three times as the
  toolbar appears and check again after a resize or title change. Perch
  reads each capture in memory and drops it.
- **Menu bar only.** `LSUIElement` apps are accepted. Settings opens from the
  menu and when the app is opened again.
- **Floating above other apps.** Several store apps do this. Perch shows only
  windows the user perches.
- **Paying elsewhere.** Nothing in the store build may point to another way
  to buy (guideline 3.1.1): Settings thanks the buyer instead of the source
  build's "Buy Perch", and its help link opens the guide on GitHub rather
  than the website's page for Perch, which sells the download
  (`Edition.helpLink`, with a test). The README, one step away through "Source
  on GitHub" and the guide, leads with the App Store version and names no
  price, but it does link the direct download's page. If review objects, a
  help page on sugarhouse.tech that does not sell is the fix: point
  `PerchInfo.guide` at it.
- **Forwarding, if it is ever added back.** Posting events works in the sandbox
  with the PostEvent permission, but a clipboard manager was refused twice
  under 2.4.5 for exactly that ([thread 820594](https://developer.apple.com/forums/thread/820594)).
  `Edition.forwardsEvents` is the switch.
