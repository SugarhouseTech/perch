---
name: perch-storm-test
description: Measure that Perch stays quiet under a window that resizes or hangs constantly. Use after changing anything that reacts to window moves, resizes, focus, Accessibility or capture, or when asked to storm-test Perch.
---

Perch runs all day; it must never cause runaway work in itself (timers, AX calls, captures) or in
other apps (waking a lazy accessibility tree again and again). Re-reading after a resize is fine;
doing it every second is not. This is measurement only: change nothing while it runs.

Preserve the user's keyboard focus. Start with the
resize and retry model tests and passive observation of normal use. Report
those separately from a live storm. Use an isolated desktop for the live
test when available. On a shared desktop, arrange a brief focus handoff
with the user before starting the storm app. Without one, defer the live
portion. Never reactivate a test window after the user switches away.

1. Install the build under test (`perch-try-build`) and turn on the debug log:
   `defaults write tech.sugarhouse.Perch debugLogging -bool true`. Log: `~/Library/Logs/Perch/perch.log`.
2. Make a throwaway storm app outside the repo (a few lines of AppKit run with `swift`): one window
   that resizes itself at 60 Hz, then hangs its main thread for 3 s, then repeats.
3. Focus it once and verify the exact target before perching it. If focus
   changes before perching, stop and clean up without sending a shortcut.
   Once perched, return focus to the previous app if the test app still
   has focus. Record for a minute: `ps -o %cpu= -p <perch pid>` every few seconds,
   and the count of `titlebar slot` lines in the log over the same window.
4. Pass: Perch's CPU settles near idle between bursts, log lines stay bounded (no per-frame
   re-measuring, retries stop at their limit), and the hang does not stall Perch's main thread.
5. Stop the storm app by its PID, remove any per-app position or setting the run saved, and turn
   the debug log off again if it was off before.
6. Report the CPU numbers, log line counts per interval, and the build measured.
