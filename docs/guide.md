# Perch guide

The [README](../README.md) covers installing Perch and the basics. This is
everything else.

## Perching and unperching

Each of these perches the window you're using, and unperches it if it is
already perched:

- Press `control` `command` `P`. Change or clear the shortcut in Settings.
- Click the robin in the window's title bar. A perched window
  shows a perched robin in an orange ring; click it to unperch.
- Click the menu bar icon and choose the window at the top.

If Perch cannot find room between the toolbar controls, it leaves the button
out. The shortcut and menu still work.

The menu lists every perched window. Choose one to unperch it, or choose
**Unperch All**. These actions are also available while Perch is paused.
Perch unperches closed windows by itself.

A new perch appears when you switch to another app. A full-window perch
steps aside while its source app is in front. A crop can stay visible while
you use a different window in the same app.

## Cropping

Keep just part of a window in view, such as a score on a web page or the
last lines of a log.

| To | Do |
|---|---|
| Crop | `option`-drag across the perched window |
| Crop again | `option`-drag inside the crop |
| Show the whole window | `option`-click it |
| Move it | Drag it |
| Show more or less around it | Drag an edge or corner |

A crop is a fixed area of the window. If the content scrolls, reflows or the
window is resized, what you wanted can move out of it. Switching tabs changes
what it shows, so to watch one tab, drag it into its own window first. A
minimised window stops updating.

## Clicking and scrolling a perched window

Typing goes to the app you're using. To type in the original window, use
the click or `command`-click gesture for your macOS version below.

### macOS 27 and later

| Action | Result |
|---|---|
| Click | Takes you to the real window |
| Scroll vertically | Scrolls the real window, if **Scroll a perched window without switching to it** is on and the app supports it |
| `option`-drag | Crops |

Scrolling without switching is off by default on macOS 27 and later. It uses
Accessibility, and some apps don't expose scroll controls. If Perch says
**Can’t scroll here. Click to open.**, click the copy to scroll in the original.

### macOS 14 to 26

With **Click and scroll a perched window without switching to it** on (the
default), clicks, drags and scrolling on a full-window copy go straight to
the real window, so buttons, links and text selection work in place.
`command`-click takes you to the real window. With it off, a plain click
takes you there. In a crop,
a plain click opens the real window and dragging moves the crop.

## Settings

Open **Settings…** from the menu bar icon, or open Perch again while it is
running. If an update window is already open, reopening Perch brings it to
the front, even with the menu bar and Dock icons hidden.

[See General and Updates in the direct download](images/settings.png).

The top of Settings shows the version and whose licence Perch runs under,
with links to the Perch website, managing your licence, the source on
GitHub, and support (the copy button beside the address copies it). The
sidebar has two panes: **General** and **Apps**.

**General**:

- **Perching**: the shortcut; the perch and unperch buttons, and whether
  they go **At the right** of the title bar or **At the left**, beside the
  window's own buttons (the other side is used when there's no room); and
  whether an unperched window is brought to the front (**Leave it there**)
  or left where it was (**Hide it**).
- **Perched Windows**: clicking and scrolling without switching, and
  whether perched windows show on every desktop.
- **General** includes **Open at login**. Perch enables it on a new install
  and preserves your choice when you update.
  **Show in menu bar (top of screen)** is on by default. If you hide the icon,
  open Perch again from Applications to reach Settings. **Highlight the menu bar
  icon with a gray oval** makes the robin easier to spot on busy wallpapers.
- **License** (direct download) shows your trial or licence status. After the
  14-day trial, you can still unperch existing windows. Choose **Enter Key…**
  to activate the key from your receipt and perch more windows. **Lost your key?**
  opens the order lookup. **Deactivate This Mac** frees its place on your licence.
- **Updates** (direct download) checks daily while Perch is running.
  **Install updates automatically** is on by default. Perch can download an
  update while you work and restart once your last perched window is gone.
  Turn it off to review future updates before installing, or choose **Check for
  Updates** to check now.
- **Permissions**: what's granted, with a button for what isn't.

**Apps**: change how Perch treats an app.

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
- Choose **Add an App** to pick a running app. Click the minus button beside
  its name to forget its settings.

**Done** closes Settings and keeps Perch running in the background. **Quit Perch** exits the app.

A perched window redraws only when it changes, up to 30 times a second. To
lower that, for example to save battery while perching a video:

```sh
defaults write tech.sugarhouse.Perch captureRate -float 10
```

## Permissions

Both are in System Settings → Privacy & Security. The setup window asks for
them on first run and reappears at launch while either is missing. The menu bar
icon shows a red dot until both are granted.

- **Accessibility**: identifying the window you’re using, the shortcut, the
  title bar buttons, scrolling, and bringing windows forward.
- **Screen Recording**: showing what's in a perched window. macOS sometimes
  needs Perch restarted before this takes effect; the setup window has a
  button for it.

## Troubleshooting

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
make run       # build and open it
make install   # copy it to /Applications (INSTALL_DIR to change)
```

To update a standard source build, quit Perch, pull the latest source, run
`make install` and reopen `/Applications/Perch.app`.

So permissions survive rebuilds, sign with your own Developer ID in a
`local.mk` beside the Makefile (git ignores it):

```make
LOCAL_SIGN_ID   := Developer ID Application: Your Name (TEAMID)
LOCAL_BUNDLE_ID := com.example.Perch
```

The download is the same code built with `PERCH_DIRECT=1`, which adds
Sparkle for updates and the trial and licence.

To work on the code, start with [AGENTS.md](../AGENTS.md).
