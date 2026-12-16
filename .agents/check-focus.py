"""Exercise the shell guard with inert input. Never run the example commands."""
import json
from pathlib import Path
import subprocess


def require(condition, message):
    if not condition:
        raise SystemExit(message)


for config in (".claude/settings.json", ".codex/hooks.json"):
    hooks = json.loads(Path(config).read_text())["hooks"]["PreToolUse"]
    require(any("agentkit" in h["command"] and " guard" in h["command"]
                for group in hooks if group.get("matcher") == "Bash" for h in group["hooks"]),
            f"{config} needs the shell guard")

guard = Path.home() / ".local/bin/agentkit"
for expected, commands in {
    0: ["make storm-test", "make storm-live", "open -g /Applications/Perch.app",
        "swift test --jobs 4", "rg activate Sources"],
    2: ["open /Applications/Perch.app", "true && /usr/bin/open -b com.apple.systempreferences",
        'osascript -e \'tell application "Finder" to activate\'',
        "swift -e 'import Cocoa; app.activate()'", "swiftc storm.swift -o storm", "./storm"],
}.items():
    for command in commands:
        payload = json.dumps({"tool_input": {"command": command}})
        result = subprocess.run([guard, "guard"], input=payload, capture_output=True, text=True)
        require(result.returncode == expected, f"Unexpected verdict for {command}: {result.stderr}")

fixture = Path("scripts/Storm.swift").read_text()
require("NSApp.currentEvent?.type == .leftMouseUp" in fixture and
        "setActivationPolicy(.accessory)" in fixture, "Keep the live window behind the menu bar click")
launcher = Path("scripts/launch-background.sh").read_text()
require('exec /usr/bin/open -g "$app"' in launcher, "Launch Perch in the background")
