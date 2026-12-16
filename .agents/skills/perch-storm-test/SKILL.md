---
name: perch-storm-test
description: Measure that Perch stays quiet under a window that resizes or hangs constantly. Use after changing anything that reacts to window moves, resizes, focus, Accessibility or capture, or when asked to storm-test Perch.
---

Perch runs all day; it must never cause runaway work in itself (timers, AX calls, captures) or in
other apps (waking a lazy accessibility tree again and again). Re-reading after a resize is fine;
doing it every second is not. This is measurement only: change nothing while it runs.

Run `make storm-test` by default. It tests the resize and retry decisions
without opening windows. Report that separately from a live measurement.
Only arrange a live run when the user wants to participate.

1. Install the build under test (`perch-try-build`) and turn on the debug log:
   `defaults write tech.sugarhouse.Perch debugLogging -bool true`. Log: `~/Library/Logs/Perch/perch.log`.
2. `make storm-live` arms a **Perch Test** menu bar item for one minute.
   The user clicks it, perches the test window, then clicks **Start One-Minute Resize Test**.
   The fixture resizes at 60 Hz and stalls for three seconds per cycle.
   If it expires without a click, leave it stopped.
3. Record `ps -o %cpu= -p <perch pid>` every few seconds and count
   `titlebar slot` (store build: `titlebar look`) lines for that window.
4. Pass: Perch's CPU settles near idle between bursts, log lines stay bounded (no per-frame
   re-measuring, retries stop at their limit), and the hang does not stall Perch's main thread.
5. Stop the storm app by its PID, remove any per-app position or setting the run saved, and turn
   the debug log off again if it was off before.
6. Report the CPU numbers, log line counts per interval, and the build measured.
