#!/bin/sh
# Sending a second launch to an existing Perch can open its Settings.
set -eu
app=${1:?missing app bundle}
binary="$app/Contents/MacOS/Perch"
test -x "$binary" || { echo "Missing executable: $binary" >&2; exit 1; }

running() {
    /usr/bin/pgrep -x Perch || test "$?" = 1
}

pids=$(running)
if [ -n "$pids" ] && [ "${2:-}" = --restart-local ]; then
    # Only restart the exact local build requested by make run.
    case "$binary" in
        "$PWD"/.build/local/Perch.app/Contents/MacOS/Perch|"$PWD"/.build/mas/Perch-MAS.app/Contents/MacOS/Perch)
            for pid in $pids; do
                if [ "$(/bin/ps -p "$pid" -o comm=)" = "$binary" ]; then
                    kill "$pid"
                fi
            done
            sleep 1
            pids=$(running)
            ;;
    esac
fi
if [ -n "$pids" ]; then
    echo "Perch is already running. Skipping launch to avoid opening Settings." >&2
    exit 1
fi
exec /usr/bin/open -g "$app"
