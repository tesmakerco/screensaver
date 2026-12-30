#!/usr/bin/env bash
# screenoff.sh CASE: the real Service.qml off screen, its idle monitors swapped for
# fake/FakeIdle.qml, with stand-ins that only write down that they ran.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); case=${1:?usage: screenoff.sh CASE, see tests/run.sh}
T=$(mktemp -d /tmp/idletest-XXXX); [ -d "$T" ] || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.local/bin" "$T/bin" "$T/run" "$T/q"; chmod 700 "$T/run"
cp "$here/Service.qml" "$here/IdleModel.js" "$here"/tests/fake/*.qml "$T/q/"
sed -i 's/^  IdleMonitor {/  FakeIdle {/' "$T/q/Service.qml"
[ "$(grep -c '^  FakeIdle {' "$T/q/Service.qml")" = 3 ] || { echo "$case: FAILED, the monitors are not where this test expects them"; exit 1; }
held=false; film=0; js="" secs=9
# t: screensaver, lock and screen off in seconds, 0 for never. js: input, at seconds after
# the start. The idle starts at the start, or at the last input.
case $case in
  off) t='0,0,2'; want='screen-off' ;;                                   # only the screen
  back) t='0,0,2'; js='at(6.5)'; secs=8; want='screen-off wake' ;;        # and somebody returns
  relock) t='0,3,2'; want='screen-off lock-due lock dark' ;;             # a lock in the dark stays dark
  never) t='0,2,0'; want='lock-due lock' ;;                              # no screen-off time
  # the compositor reports activity as the screens go dark: the lock still comes
  ownoff) t='0,6,2'; js='at(2.4)'; want='screen-off lock-due lock dark' ;;
  # the same as the lock comes up: the screens still go off (the new idle asks for the
  # lock once more, which does nothing to a locked session)
  ownlock) t='0,2,6'; js='at(2.4)'; want='lock-due lock lock-due lock screen-off' ;;
  # somebody is really back at that very moment and goes on: no lock
  typing) t='0,8,3'; js='for (var i = 0; i < 16; i++) at(3.4 + i / 2)'; secs=10.5; want='screen-off wake' ;;
  # or only bumps it, and comes back to it later
  bump) t='0,9,3'; js='at(3.4); at(7.5)'; secs=10.5; want='screen-off wake' ;;
  # a film nobody asked to stay awake for: nothing until it ends, then the whole wait again
  hangs) t='0,2,0'; film=hang; want='lock-due lock' ;;           # no answer about videos: it locks
  film) t='2,4,0'; film=4.5; secs=11; want='idle-start stock lock-due lock' ;;
  # it begins after the idle did: no lock over it, and one after its end
  filmlate) t='1,3,0'; film=late; secs=12; want='idle-start stock idle-start stock lock-due lock' ;;
  # the same with the screens due to go off first
  filmoff) t='1,6,3'; film=late; secs=17; want='idle-start stock idle-start stock screen-off lock-due lock dark' ;;
  # begins late, and then no answer any more: it locks
  latehang) t='0,4,2'; film=latehang; secs=9; want='screen-off lock-due lock dark' ;;
  # an app holds the screen awake and scenesaver is broken, missing or hangs: it locks
  broken) t='0,2,0'; held=true; film=broken; want='video-start lock-due lock' ;;
  missing) t='0,2,0'; held=true; film=missing; want='lock' ;;
  heldhang) t='0,2,0'; held=true; film=hang; want='lock-due lock' ;;
  # an app takes its hold just while the first question is being answered: it locks
  heldlate) t='0,2,0'; film=slow; js='hold(2.8)'; want='video-start lock-due lock' ;;
  # a held video that is left alone (exit 4), and the hold outlasts it
  left) t='0,2,0'; held=true; film=left; secs=12; want='video-start video-start lock-due lock' ;;
  filmon) t='1,2,3'; film=99; want='' ;;
  filmback) t='2,4,0'; film=4; js='at(5.5); at(6.5); at(7.5); at(8.5)'; secs=9; want='' ;;     # somebody is there by the end
  # an app holds the screen awake with nobody there: the scene and then the lock
  hold) t='2,7,0'; held=true; want='video-start idle-start stock lock-due lock' ;;
esac
IFS=, read -r a b c <<< "$t"
cat > "$T/q/shell.qml" <<Q
import Quickshell
import QtQuick
ShellRoot {
  id: r
  Service { watchingCheckSeconds: 1; shell: ({ idleConfig: { screensaver: $a, lock: $b, screenOff: $c } }) }
  Component { id: later; Timer { running: true; onTriggered: Seat.input() } }
  function at(s) { later.createObject(r, { interval: Math.round(s * 1000) }) }
  Component { id: holder; Timer { running: true; onTriggered: Seat.held = true } }
  function hold(s) { holder.createObject(r, { interval: Math.round(s * 1000) }) }
  Component.onCompleted: { Seat.held = $held; $js }
}
Q
note() { printf '#!/bin/sh\necho %s >> %s/ran\nexit %s\n' "$1" "$T" "$3" > "$2"; }
note '$1' "$T/home/.local/bin/scenesaver" '$([ $1 = video-start ] && echo 3 || echo 1)'
export WATCHING_LIMIT=20
# "watching" is a question, not a deed, so it is not written down
S=$T/home/.local/bin/scenesaver
answer() { sed -i "2i $1" "$S"; }
since='$(awk -v s='$(date +%s.%N)' -v n=$(date +%s.%N) "BEGIN { print int((n - s) * 10) }")'   # tenths since the start
case $film in
  late) answer "[ \$1 = watching ] && { t=$since; [ \$t -gt 22 ] && [ \$t -lt 65 ]; exit; }" ;;
  latehang) answer "[ \$1 = watching ] && { [ $since -gt 30 ] && exec sleep 60; exit 1; }"; WATCHING_LIMIT=1 ;;
  hang) answer '[ $1 = watching -o $1 = video-start ] && exec sleep 60'; WATCHING_LIMIT=1 ;;
  broken) answer '[ $1 = watching ] && exit 1; [ $1 = video-start ] && { echo $1 >> '"$T"'/ran; exit 1; }' ;;
  missing) ;;
  slow) answer '[ $1 = watching ] && { sleep 1.5; exit 1; }' ;;
  left) answer "[ \$1 = watching ] && { [ $since -lt 45 ]; exit; }; [ \$1 = video-start ] && [ $since -lt 45 ] && { echo \$1 >> $T/ran; exit 4; }" ;;
  *) answer "[ \$1 = watching ] && { [ $since -lt $(awk "BEGIN { print $film * 10 }") ]; exit; }" ;;
esac
note lock "$T/bin/omarchy-system-lock" 0; note wake "$T/bin/omarchy-system-wake" 0
note dark "$T/bin/omarchy-brightness-display" 0; note stock "$T/bin/omarchy-launch-screensaver" 0
printf '#!/bin/sh\nexit 0\n' > "$T/bin/omarchy-shell"
chmod +x "$T"/bin/* "$T/home/.local/bin/scenesaver"
echo "export PATH=$T/bin:\$PATH" > "$T/home/.bash_profile"
run=(env -u WAYLAND_DISPLAY -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u QT_QPA_PLATFORMTHEME -u XDG_CURRENT_DESKTOP
     HOME="$T/home" XDG_RUNTIME_DIR="$T/run" QT_QPA_PLATFORM=offscreen)
[ "$film" = missing ] && rm "$S"
[ "$("${run[@]}" bash -lc 'command -v omarchy-system-lock')" = "$T/bin/omarchy-system-lock" ] || { echo "$case: stand-ins not in use, stopped"; exit 1; }
"${run[@]}" timeout "$secs" qs -p "$T/q" > "$T/log" 2>&1
got=$(paste -sd' ' "$T/ran" 2>/dev/null)
if [ "$got" = "$want" ]; then echo "$case: ok ($got)"
else echo "$case: FAILED, ran '$got', wanted '$want'"; grep -aE 'omarchy idle|rror' "$T/log" | tail -${TAIL:-12}; exit 1; fi
