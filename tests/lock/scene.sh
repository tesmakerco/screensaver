#!/bin/bash
# The real shell/shell.qml at the lock time, off screen: without lockWaits it leaves and
# locks, with it it stays. Only its window type is swapped (a layer needs a compositor).
B=$(cd "$(dirname "$0")" && pwd); bad=0
unset QT_QPA_PLATFORMTHEME XDG_CURRENT_DESKTOP WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
for waits in false true; do
  export T=$(mktemp -d /tmp/locktest-scene-XXXX); [ -d "$T" ] || exit 1
  mkdir -p $T/run $T/s $T/home; chmod 700 $T/run; cp -r $B/../../shell $T/q
  sed -i -e 's/^    PanelWindow {/    FloatingWindow {/' -e '/^ *WlrLayershell\./d' -e '/^ *exclusionMode:/d' -e '/^ *anchors { *top: true/d' $T/q/shell.qml
  grep -q '^    FloatingWindow {' $T/q/shell.qml || { echo "scene: FAILED, no PanelWindow to swap"; exit 1; }
  echo "{\"scene\":\"wallpaper\",\"scenes\":[{\"id\":\"wallpaper\",\"file\":\"Wallpaper.qml\"}],\"play\":false,\"config\":{\"lockWaits\":$waits,\"interactiveMinutes\":0,\"speed\":1},\"screens\":{}}" > $T/s/scene.json
  ( sleep 3; touch $T/s/lock-due ) &
  HOME=$T/home PATH=$B/bin:$PATH SCENESAVER_DIR=$T/s XDG_RUNTIME_DIR=$T/run QT_QPA_PLATFORM=offscreen timeout 9 qs -p $T/q > $T/log 2>&1; code=$?
  got="$(cat $T/locks 2>/dev/null | wc -l) $([ $code = 124 ] && echo stays || echo left)"
  [ $waits = false ] && want="1 left" || want="0 stays"
  [ "$got" = "$want" ] || { bad=1; echo "scene: FAILED with lockWaits $waits: $got, wanted $want"; grep -aE 'ERROR|WARN' $T/log | tail -5; }
  wait; rm -rf $T
done
# A made vivarium that is told nothing about the desktop and then breaks: snow takes over,
# on what the launcher itself writes for such a one.
export T=$(mktemp -d /tmp/locktest-scene-XXXX); [ -d "$T" ] || exit 1
mkdir -p $T/run $T/s $T/home/.local/share/scenesaver/vivariums/broken; chmod 700 $T/run; cp -r $B/../../shell $T/q
sed -i -e 's/^    PanelWindow {/    FloatingWindow { implicitWidth: 800; implicitHeight: 600/' -e '/^ *WlrLayershell\./d' -e '/^ *exclusionMode:/d' -e '/^ *anchors { *top: true/d' $T/q/shell.qml
echo 'function frame() { nothing.here() }' > $T/home/.local/share/scenesaver/vivariums/broken/scene.js
echo '{"format": 1, "name": "Broken", "about": "It breaks.", "settings": [{"id": "flakes", "type": "choice", "name": "Flakes", "default": "deep", "options": [{"value": "deep", "label": "Deep"}, {"value": "flat", "label": "Flat"}]}]}' > $T/home/.local/share/scenesaver/vivariums/broken/vivarium.json
HOME=$T/home XDG_RUNTIME_DIR=$T/run PATH=$B/bin:$PATH python3 -B - $B/../../bin/scenesaver $T/s/scene.json <<'P'
import importlib.machinery, importlib.util, json, shutil, sys
load = importlib.machinery.SourceFileLoader("launcher", sys.argv[1]); S = importlib.util.module_from_spec(importlib.util.spec_from_loader("launcher", load)); load.exec_module(S)
S.hypr = lambda what: [{"name": "one", "scale": 1, "width": 800, "height": 600, "x": 0, "y": 0, "activeWorkspace": {"id": 1}}] if what == "monitors" else []
S.prepare("broken", True, S.load_config())
info = json.loads((S.RUNTIME / "scene.json").read_text())
info["screens"] = {name: info["screens"]["one"] for name in ("", "offscreen", "one")}
open(sys.argv[2], "w").write(json.dumps(info))
P
HOME=$T/home PATH=$B/bin:$PATH SCENESAVER_DIR=$T/s XDG_RUNTIME_DIR=$T/run QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH=$B/../../box/import QML2_IMPORT_PATH=$B/../../box/import SCENESAVER_TEST=1 SCENESAVER_WARP=30 timeout 17 qs -p $T/q > $T/log 2>&1
grep -q 'nothing is not defined' $T/log && grep -q 'showing snow' $T/log && grep -aqE 'snow t=[0-9]+ mean=[0-9].* landed=[1-9]' $T/log || { bad=1; echo "scene: FAILED, no snow for one that breaks"; tail -8 $T/log; }
rm -rf $T
# what the scenes read from shell.qml has to be there: a missing one is silently undefined
# (paused comes from the bench)
for n in $(grep -hoE '\bapp\.[a-zA-Z]+' $B/../../shell/*.qml | sort -u | sed 's/app\.//' | grep -vx paused); do
  grep -qE "(property [a-z]+|function|id:) $n\b" $B/../../shell/shell.qml || { bad=1; echo "scene: FAILED, shell.qml has no $n"; }
done
# Box.qml has to use the name the built box goes by, or nothing people made would load
t=$B/../../box/import/Wallbox; grep -q 'WallpaperBox {' $B/../../shell/Box.qml && { [ ! -d $t ] || grep -q 'WallpaperBox' $t/*.qmltypes; } || { bad=1; echo "scene: FAILED, Box.qml and box/ disagree about the name"; }
[ $bad = 0 ] && echo "scene: ok"; exit $bad
