# Perch

Keep any Mac window in view. Perch floats a live copy of a window above
everything else, like picture-in-picture for any app: a chart, a chat or a
build log stays on screen while you work somewhere else.

![A Preview window perched over a TextEdit document](docs/images/pinned.png)

## Install

Perch needs macOS 14 or later.

**Download** it from [sugarhouse.tech/products/perch](https://sugarhouse.tech/products/perch/).
It's free for 14 days, then $6 once. The signed, notarised download checks
for updates daily while Perch is running. Automatic installation waits until
your last window is unperched before restarting. You can turn it off in
**Settings → General**.

**Or build it** yourself, free, with the Xcode command line tools
(Swift 6.2 or later):

```sh
git clone https://github.com/SugarhouseTech/perch.git
cd perch
make install
```

Open Perch from `/Applications`. Setup asks for Accessibility and Screen
Recording. On a new install, Perch also registers to open at login. You can
change that in **Settings → General**.

## Use

- **Perch a window**: press `control` `command` `P`, click the robin in its
  title bar, or pick it from the menu bar icon. Do the same to unperch.
- **Keep part of it**: `option`-drag across a perched window. `option`-click
  to show the whole window again.
- **Go to the real window** with a click on the perched copy on macOS 27 or
  later. On macOS 14–26, use `command`-click.

When you switch to a perched window's app, the full-window copy steps
aside, then comes back when you leave. A crop can stay visible while you
use another window in the same app.

The [guide](docs/guide.md) covers the rest: clicking and scrolling perched
windows, cropping, every setting, troubleshooting, and building from source.

## Privacy

Perch keeps the live image of each perched window in memory on your Mac.
It never saves or uploads a recording. The direct download contacts
sugarhouse.tech for updates and Polar when you activate a licence key or
deactivate a Mac. A key activated before Perch 1.1 is also checked with
Polar once, when you open Settings, to show the email it was bought with;
Perch keeps that email with the key in your Keychain. The standard source build runs offline.

## Credits

Perch began as [WindowPin](https://github.com/PerpetualBeta/WindowPin) by
Jonathan Hollin of [Jorvik Software](https://jorviksoftware.cc/), who
generously released it into the public domain. Jonathan built the heart of
Perch: live window copies, cropping, and scrolling them on macOS 27. Perch
keeps WindowPin's full history. Thank you, Jonathan.

## License

Public domain under [the Unlicense](LICENSE), like the original.
