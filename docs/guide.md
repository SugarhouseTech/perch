# Perch guide

The [README](../README.md) covers installing Perch and the basics. This is
everything else.

## Perching and unperching

Each of these perches the window you're using, and unperches it if it is
already perched:

- Press `control` `command` `P`. Change or clear the shortcut in Settings → Behavior.
- Click the robin in the window's title bar. A perched window
  shows a robin on a branch. Click it to unperch.
- Click the menu bar icon and choose the window at the top.

If Perch cannot find room between the toolbar controls, it leaves the button
out. The shortcut and menu still work.

The menu lists every perched window. Choose one to unperch it, or choose
**Unperch All**. These actions are also available while Perch is paused.
Perch unperches closed windows by itself.

A new perch appears when you switch to another app. A perched window steps
aside while its source app is in front.

## Clicking and scrolling a perched window

Typing goes to the app you're using. In the **App Store edition**, click a
copy to bring its app forward. If the app has several windows, select the
one you want. Scroll in the original window.

The gestures below apply to the **direct download and source build**.

### macOS 27 and later

| Action | Result |
|---|---|
| Click | Takes you to the real window |
| Scroll vertically | Scrolls the real window, if **Scroll a perched window without switching to it** is on and the app supports it |

Scrolling without switching is off by default on macOS 27 and later. It uses
Accessibility, and some apps don't expose scroll controls. If Perch says
**Can’t scroll here. Click to open.**, click the copy to scroll in the original.

### macOS 14 to 26

With **Click and scroll a perched window without switching to it** on (the
default), clicks, drags and scrolling on a full-window copy go straight to
the real window, so buttons, links and text selection work in place.
`command`-click takes you to the real window. With it off, a plain click
takes you there.

## Settings

Open **Settings…** from the menu bar icon, or open Perch again while it is
running. If an update window is already open, reopening Perch brings it to
the front, even with the menu bar and Dock icons hidden.

The top of Settings shows the version, a help link, the source on GitHub,
and a support address you can copy. The direct download also shows your
trial or licence status and a **Manage License** link. The sidebar remembers
the pane you last used.

### General

- **Open at login** is off by default in the App Store edition. The direct
  download and source build enable it on first launch. Updates preserve
  your choice.
- **Show in menu bar (top of screen)** is on by default. If you hide the icon,
  open Perch again from Applications to reach Settings. **Highlight the menu bar
  icon with a gray oval** makes the robin easier to spot on busy wallpapers.
- **Permissions** shows what’s granted and how to restore access.

### Behavior

- **Perching** sets the shortcut and whether an unperched window comes
  to the front (**Leave it there**) or stays where it was (**Hide it**).
- **Title Bar Buttons** lets you try the robin on a sample window. Click it
  to perch or unperch the sample, or choose **Perched, inactive** to see how
  it looks when you switch windows. The sample never affects a real window.
  Choose which buttons appear and whether to start looking for room at the
  left (the default) or the right of the title bar.
- **Show buttons in color** is on by default. Turn it off for gray robins.
  To keep color only while the window is active, leave it on and enable
  **Fade to gray when the perched window is inactive**. The menu bar icon
  stays the same.
- **Perched Windows** lets you show perched windows on every desktop. The
  direct download and source build also have the interaction settings above.

### Custom App Rules

- **Pause Perch while this app is in front** hides perched windows and their
  buttons on every display, stops capture, and lets the app use the perch
  shortcut. Switch away to resume with the windows that are still open.
- **Ignore this app**: no buttons, and its windows can't be perched.
- **Button position** and **Button height**: where the perch button goes.
  Drag the button along a title bar to set these for its app, which is then
  listed here. It snaps to the height of the window's own buttons, or of the
  control beside it; dropped there, it follows the app's buttons and no
  height is listed. Dropped near an edge, it keeps its distance from that
  edge (**pt from the left** or **pt from the right**); further in, it keeps
  its share of the width as the window is resized (**% across**). A window
  too narrow for the position gets the usual placement until it is wide
  enough again. Discord and Obsidian are set up already.
- **Show the button only when window is perched**.
- Choose **Add an App** to pick a running app. Perch places the button
  automatically and remembers the side selected in **Behavior** for that app,
  even if you change the default later. Click the minus button beside its
  name to forget its settings.

### License & Updates (direct download only)

- **License** shows your trial or licence status. After the
  14-day trial, you can still unperch existing windows. Choose **Enter Key…**
  to activate the key from your receipt and perch more windows. **Lost your key?**
  opens the order lookup. **Deactivate This Mac** frees its place on your licence.
- **Updates** checks daily while Perch is running.
  **Install updates automatically** is on by default. Perch can download an
  update while you work and restart once your last perched window is gone.
  Turn it off to review future updates before installing, or choose **Check for
  Updates** to check now.

### Closing Settings

**Done** closes Settings and keeps Perch running in the background. **Quit Perch** exits the app.

A perched window redraws only when it changes, up to 30 times a second. To
lower that, for example to save battery while perching a video:

```sh
defaults write tech.sugarhouse.Perch captureRate -float 10
```

## Permissions

Open System Settings → Privacy & Security. The App Store edition needs only
Screen Recording. Other editions also use Accessibility. While a permission
is missing, Perch shows a red dot in the menu bar and opens Setup at launch.
Click Perch in the Dock to return to an open Setup window.

- **Accessibility**: identifying the window you’re using, the shortcut, the
  title bar buttons, scrolling, and bringing windows forward.
- **Screen Recording**: showing what's in a perched window. macOS sometimes
  needs Perch restarted before this takes effect; the setup window has a
  button for it. The App Store version, which can't use Accessibility, also
  glances at the top of the window you're using to place its perch button;
  nothing is kept.

## Troubleshooting

**Screen Recording is on, but Perch still asks for access.** This can happen
after switching between the download and the App Store edition.

1. Choose **Finish Setting Up** in the Perch menu, then **Troubleshoot…**.
   Restart Perch once. This closes perched copies.
2. If it still asks, use **Show in Finder** in **Troubleshoot…** to identify
   the running copy. Open **Screen & System Audio Recording** under
   **Privacy & Security**. Use the screen recording list, above audio only.
3. If you can identify that copy, select it and click **−**, then click **+**
   and add the app you found in Finder. Turn it on and choose **Quit & Reopen**
   if asked. Leave other copies alone.
4. Perch a window and switch apps. Check that its live copy updates.

**The shortcut or buttons stopped working after a rebuild.** An ad hoc build
can lose its Accessibility grant when you replace it. Remove Perch from the
Accessibility list and add it again. For future builds, use the same bundle
identifier and Developer ID each time (see [Building](#building)).

**A perched window says Capture stopped.** Click **Retry** on the perched
copy. If Screen Recording is missing, grant it in Setup and restart Perch
if prompted.

**The menu bar icon is missing.** Open Perch again from Applications. In
**Settings → General**, turn on **Show in menu bar (top of screen)**.
If a menu bar manager still can't find it, check that you're running the
copy in `/Applications`.

**A perched window is stuck on screen.** Choose **Unperch All**, or quit
Perch.

## Building

```sh
make test      # unit tests
make app       # .build/local/Perch.app, signed ad hoc
make run       # build and launch in the background
make install   # copy it to /Applications (INSTALL_DIR to change)
```

To update a standard source build, quit Perch, pull the latest source, run
`make install` and then `make launch-installed`.

The test bundle applies a process sandbox before tests run, including
when invoked with `swift test`. If macOS cannot block access to WindowServer
and Launch Services, the tests stop. The app itself does not load this code.

`make storm-test` exercises resize and retry decisions without a window.
For a live check, `make storm-live` adds a **Perch Test** menu bar item for
one minute. Click it, perch the window and start the test when ready.

So permissions survive rebuilds, sign with your own Developer ID in a
`local.mk` beside the Makefile (git ignores it):

```make
LOCAL_SIGN_ID   := Developer ID Application: Your Name (TEAMID)
LOCAL_BUNDLE_ID := com.example.Perch
```

Both local install targets check an existing app’s signing requirements before
replacing it. If they disagree, keep the installed copy. Use a separate
`LOCAL_BUNDLE_ID` and `INSTALL_DIR` for development. An ad hoc signature
can change on each build. See [permission upgrade checks](permission-upgrades.md).

The download is the same code built with `PERCH_DIRECT=1`, which adds
Sparkle for updates and the trial and licence.

To work on the code, start with [AGENTS.md](../AGENTS.md).
