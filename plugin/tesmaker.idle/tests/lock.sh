#!/usr/bin/env bash
# lock.sh CASE: loads the real Service.qml off screen with a stand-in scenesaver and
# omarchy-system-lock, calls lockSystem(), and counts the plain locks that ran.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); case=$1
T=$(mktemp -d /tmp/idletest-XXXX); [ -d "$T" ] || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.local/bin" "$T/bin" "$T/run" "$T/q"; chmod 700 "$T/run"
cp "$here/Service.qml" "$here/IdleModel.js" "$T/q/"
printf 'import Quickshell\nimport QtQuick\nShellRoot {\n  Service { id: s }\n  Timer { interval: 500; running: true; onTriggered: s.lockSystem("test") }\n  Timer { interval: 1000; running: "%s" === "busy"; onTriggered: s.lockSystem("test again") }\n}\n' "$case" > "$T/q/shell.qml"
printf '#!/bin/sh\n[ "$1" = watching ] && exit 1\necho x >> %s/handoffs\n' "$T" > "$T/home/.local/bin/scenesaver"
case $case in
  clean) want=0; echo 'exit 0' ;;                    # it saw to the lock
  absent) want=1; echo 'exit 1' ;;                   # no scene: the || locks
  killed) want=1; echo 'kill -9 $$' ;;               # only scenesaver dies: the || locks
  allkilled) want=1; echo 'kill -9 $PPID $$' ;;      # its shell too: only the retry is left
  lockfails) want=2; echo 'exit 1' ;;                # the lock fails: one more, then no loop
  busy) want=0; echo 'sleep 3' ;;                    # a second deadline does not stack up
esac >> "$T/home/.local/bin/scenesaver"
printf '#!/bin/sh\necho x >> %s/locks\nexit %s\n' "$T" "$([ "$case" = lockfails ] && echo 1 || echo 0)" > "$T/bin/omarchy-system-lock"
for c in omarchy-shell omarchy-system-wake omarchy-launch-screensaver; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"; done
chmod +x "$T"/bin/* "$T/home/.local/bin/scenesaver"
# Service.qml uses login shells, so the stand-ins must win there too
echo "export PATH=$T/bin:\$PATH" > "$T/home/.bash_profile"
run=(env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u QT_QPA_PLATFORMTHEME -u XDG_CURRENT_DESKTOP
     HOME="$T/home" XDG_RUNTIME_DIR="$T/run" QT_QPA_PLATFORM=offscreen)
[ "$("${run[@]}" bash -lc 'command -v omarchy-system-lock')" = "$T/bin/omarchy-system-lock" ] || { echo "$case: stand-ins not in use, stopped"; exit 1; }
"${run[@]}" timeout 6 qs -p "$T/q" > "$T/log" 2>&1
got=$(cat "$T/locks" 2>/dev/null | wc -l); hand=$(cat "$T/handoffs" 2>/dev/null | wc -l)
if [ "$got" = "$want" ] && [ "$hand" = 1 ]; then echo "$case: ok ($got plain locks)"
else echo "$case: FAILED, $got plain locks, wanted $want; $hand hand-offs"; grep -aE 'omarchy idle|rror' "$T/log" | tail; exit 1; fi
