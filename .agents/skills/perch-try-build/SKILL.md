---
name: perch-try-build
description: Install a fresh Perch build to try a change in the real app, and prove the running copy is the new one. Use when asked to install, try, run or hand over a build of Perch (full or App Store variant).
---

The installed app in `/Applications` holds the Accessibility and Screen Recording grants, so real
behaviour is tried there, never from `.build/`.

1. `local.mk` must set `LOCAL_SIGN_ID` to a Developer ID (in a worktree, symlink the main
   checkout's `local.mk` first). An ad hoc build loses the grants and the app asks again; the store
   variant refuses to build without one.
2. Build and install: `make install` (Perch.app) or `make mas-install` (Perch-MAS.app). Quit the
   other variant while trying one: both want the same shortcut.
3. Quit the running copy by its exact PID (`pgrep -lf /Applications/Perch.app`, then `kill <pid>`),
   never by name, and confirm it is gone.
4. Launch in the background with `open -g /Applications/Perch.app` (or
   `Perch-MAS.app`). Verify without activating other apps or switching Spaces.
5. Prove it: `pgrep -lf /Applications/Perch.app` shows a new PID started after the build, and
   `codesign -dv /Applications/Perch.app 2>&1` shows the Developer ID authority and a CDHash that
   matches the freshly built bundle in `.build/` (`codesign -dv` on that too).
6. Report: which variant, the PID, the signing authority, and what was exercised. An install is not
   evidence of behaviour; say what you actually tried.
