#!/usr/bin/env bash
# The idle service's lock, off screen (about 20 s). Never touches the real session.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 qml6 model.test.qml; bad=$?
python3 -B power-test.py || bad=1
pids=(); for c in clean absent killed allkilled lockfails busy; do ./lock.sh $c & pids+=($!); done
for c in off back relock never ownoff ownlock typing bump hold film filmlate filmoff latehang broken missing heldhang heldlate left filmon filmback hangs; do ./screenoff.sh $c & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || bad=1; done
[ $bad = 0 ] && echo "all good" || { echo FAILED; exit 1; }
