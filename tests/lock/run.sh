#!/bin/bash
# Every way the scene can end or stick after the lock time, all at once (about 2 minutes).
# gives and stays have lockWaits off: the scene locks by itself, or does not and lock-due does.
# Everything must say end=LOCKED, except: calm and gap (nothing wrong, or the pid file
# away for a restart: no lock) and quick
# (locked, then unlocked straight away: must not lock again, so locks=1 end=no).
cd "$(dirname "$0")" || exit 1; out=$(mktemp)
for c in crash killscene killowner killboth stop hangscene hangowner hangboth failtwice leave dark darkfails gives stays reusedpid beforekill quick calm gap; do ./case.sh $c 2>/dev/null >> "$out" & done
for c in killboth killall leave; do ./own.sh $c 2>/dev/null >> "$out" & done; wait
sort "$out"; bad=$(grep -vE 'end=LOCKED|quick:.*locks=1 .*end=no|(calm|gap):.*locks=0 .*end=no' "$out"); n=$(wc -l < "$out")
python3 -B ./settings.py || bad=settings
python3 -B ./video.py || bad=video
python3 -B ./vivariums.py || bad=vivariums
./scene.sh || bad=scene
./applet.sh || bad=applet
grep -q SCREENS-LEFT-ON "$out" && bad=screens; rm -f "$out"
[ -z "$bad" ] && [ "$n" = 22 ] && echo "all good" || { echo "FAILED ($n of 22 ran): $bad"; exit 1; }
