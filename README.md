# Perch

Keep any Mac window in view. Perch floats a live copy of a window above
everything else, like picture-in-picture for any app: a chart, a chat or a
build log stays on screen while you work somewhere else.

![A Preview window perched over a TextEdit document](docs/images/pinned.png)

## Install

Perch needs macOS 14 or later. It comes in two versions, from the same code.

**Perch on the Mac App Store** is coming soon. The store installs and
updates it, and it needs only the Screen Recording permission.

**The direct download** from [sugarhouse.tech/products/perch](https://sugarhouse.tech/products/perch/)
does more, with the Accessibility permission the App Store doesn't allow:

- Click and scroll inside a perched window without leaving what you're doing.
- A click on a perched window brings forward that exact window, not just its app.
- The robin asks the app where its toolbar controls are. If a window's title
  changes, the robin waits for it to settle before checking for room again.
- The robin keeps up with windows you move with the keyboard or a window manager.

It has a free trial and updates itself; automatic installs wait until your
last window is unperched. You can turn them off in **Settings → License & Updates**.

**Or build it** yourself, free, with the Xcode command line tools
(Swift 6.2 or later). This builds the direct download's version, without the
trial or updates:

```sh
git clone https://github.com/SugarhouseTech/perch.git
cd perch
make install
```

Open Perch from `/Applications`. Setup asks for the permissions your version
needs. The direct download and the source build also register to open at login
on a new install; the App Store version waits for you to turn that on. Either
way, it's in **Settings → General**.

## Use

- **Perch a window**: press `control` `command` `P`, click the robin in its
  title bar, or pick it from the menu bar icon. Do the same to unperch.
- **Return to the app** by clicking the perched copy. The App Store edition
  brings the app forward, so you may need to select the window. The direct
  download and source build take you to the window itself. On macOS 14–26,
  use `command`-click if ordinary clicks go through to the window.

When you switch to a perched window's app, the copy steps aside, then
comes back when you leave.

The [guide](docs/guide.md) covers the rest: clicking and scrolling perched
windows, every setting, troubleshooting, and building from source.

## Privacy

Perch keeps the live image of each perched window in memory on your Mac.
It never saves or uploads a recording. The App Store version also glances at
the top of the window you're using, to place the robin clear of its title and
buttons; that too is read in memory and dropped. It contacts no one.

The direct download contacts sugarhouse.tech for updates and Polar when you
activate a licence key or deactivate a Mac. A key activated before Perch 1.1
is also checked with Polar once, when you open Settings, to show the email it
was bought with; Perch keeps that email with the key in your Keychain. The
source build runs offline.

## Credits

Perch began as [WindowPin](https://github.com/PerpetualBeta/WindowPin) by
Jonathan Hollin of [Jorvik Software](https://jorviksoftware.cc/), who
generously released it into the public domain. Jonathan built the heart of
Perch: live window copies, cropping, and scrolling them on macOS 27. Perch
keeps WindowPin's full history. Thank you, Jonathan.

## License

Public domain under [the Unlicense](LICENSE), like the original.
