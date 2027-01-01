#!/bin/bash
# The real applet with the shell's own controls, off screen and with settings of its own:
# a pick for one power source must not show on the other, "Comes up after" is there whenever
# something comes up, the launcher saves what is picked, and the list that adds the times up. Then a vivarium's own page: its looks, its settings and its own speed.
B=$(cd "$(dirname "$0")" && pwd); O=/usr/share/omarchy/shell
unset QT_QPA_PLATFORMTHEME XDG_CURRENT_DESKTOP WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE
T=$(mktemp -d /tmp/locktest-applet-XXXX); [ -d "$T" ] || exit 1
mkdir -p $T/q $T/run $T/home/.local/bin; chmod 700 $T/run
cp -r $O/Commons $O/Ui $T/q/; cp "${1:-$B/../../plugin/tesmaker.idlescene/Panel.qml}" $T/q/Applet.qml
# the popup needs a compositor: a plain item takes its place
printf '%s\n' 'import QtQuick' 'Item { default property alias content: box.data; property var anchorItem; property var owner; property var bar; property bool open; property var focusTarget; property real contentWidth: 360; property real contentHeight; function fittedContentWidth(w) { return w } function fittedContentHeight(h) { return h } Item { id: box; width: 360; height: 900 } }' > $T/q/Ui/KeyboardPanel.qml
ln -s $B/../../bin/scenesaver $T/home/.local/bin/scenesaver
# one that somebody made
mkdir -p $T/home/.local/share/scenesaver/vivariums/made
echo 'function frame() { draw.clear("#000000") }' > $T/home/.local/share/scenesaver/vivariums/made/scene.js
echo '{"format": 1, "name": "Made", "about": "A test.", "by": "someone", "sees": "picture"}' > $T/home/.local/share/scenesaver/vivariums/made/vivarium.json
cat > $T/q/shell.qml <<'Q'
import QtQuick
import Quickshell
import qs.Commons
ShellRoot {
  id: test
  property bool bad: false
  function check(name, got, want) { if (got !== want) { bad = true; console.log("applet: FAILED " + name + ": " + got + ", wanted " + want) } }
  function find(item, what) {
    if (what(item)) return item
    var kids = item.data || []
    for (var i = 0; i < kids.length; i++) { var hit = kids[i] ? find(kids[i], what) : null; if (hit) return hit }
    return null
  }
  FloatingWindow {
    visible: true
    Applet { id: applet; bar: ({ foreground: "#ffffff", background: "#000000", fontFamily: "sans", vertical: false, barSize: 30 }) }
  }
  Timer {
    interval: 1500; running: true
    onTriggered: {
      var menu = test.find(applet, function(i) { return i && i.currentLabel !== undefined && i.options !== undefined })
      var list = menu ? test.find(menu, function(i) { return i && i.contentItem && i.contentItem.selectCurrent !== undefined }) : null
      if (!list) { console.log("applet: FAILED, no menu found"); Qt.quit(); return }
      var starts = test.find(applet, function(i) { return i && i.label === "Comes up after" && i.setting !== undefined })
      function starting(name, want) { check(name, starts.visible ? starts.valueText : "hidden", want) }
      function pick(id) { list.contentItem.currentIndex = list.contentItem.indexOfValue(id); list.contentItem.selectCurrent() }
      // seen on 2026-12-29: battery on nothing, plugged in on snow, then snow for both
      applet.power = "battery"; pick("none"); starting("battery on nothing", "hidden")
      applet.power = "plugged"; pick("snow"); starting("plugged in on snow", "5 min")
      applet.power = "battery"; check("the menu says why it is hidden", menu.value, starts.visible ? "snow" : "none")
      pick("snow"); starting("battery from nothing to snow", "2.5 min")
      applet.power = "plugged"; starting("over to plugged in", "5 min")
      pick("none"); starting("plugged in on nothing", "hidden")
      applet.power = "battery"; starting("battery keeps its own", "2.5 min")
      applet.power = "plugged"; pick("wet"); starting("plugged in from nothing to rain", "5 min")
      applet.power = "battery"; pick("none")
      applet.power = "plugged"; pick("snow")
      check("plugged in shows its own pick", menu.value, "snow")
      applet.power = "battery"
      check("battery shows its own pick", menu.value, "none")
      applet.power = "plugged"
      check("and back", menu.value, "snow")
      function says(name, cfg, power, want) { applet.cfg = Object.assign({}, applet.cfg, cfg); applet.power = power; check(name, applet.steps().map(function(s) { return applet.minutesText(s[0]) + " " + s[1] }).join(", "), want) }
      says("battery, nothing comes up", { batteryLock: 4, batteryOff: 5, batteryLit: 30, batterySleep: 1 }, "battery", "4 min Locks, 4.5 min Screen goes dark, 5 min Goes to sleep")
      says("the screen goes off first", { batteryOff: 2 }, "battery", "2 min Screen goes dark, 4 min Locks, 5 min Goes to sleep")
      says("5 s lit, no screen off, no sleep", { batteryOff: 0, batteryLit: 5, batterySleep: 0 }, "battery", "4 min Locks, 4 min 5 s Screen goes dark")
      says("a scene that plays on", { pluggedStart: 5, pluggedLock: 12, pluggedOff: 180, pluggedLit: 300, lockWaits: true }, "plugged", "5 min Snow comes up, 12 min Password needed to get back in, 3 h Screen goes dark")
      says("a scene that gives way", { lockWaits: false }, "plugged", "5 min Snow comes up, 12 min Locks, 17 min Screen goes dark")
      says("never locks", { pluggedLock: 0, pluggedOff: 0 }, "plugged", "5 min Snow comes up")
      check("it says that nothing locks", applet.warning(), "It never asks for your password by itself.")
      // a vivarium's own page: what is pressed there goes through the launcher
      function wall(id) { return applet.scenes.filter(function(s) { return s.id === id })[0] }
      applet.page = "burrow"
      var war = test.find(applet, function(i) { return i && i.visible && i.text === "War" && i.clicked !== undefined && i.iconSpinning !== undefined })
      if (war) war.clicked(); else check("Burrow's page has its looks", "no", "yes")
      applet.tune("burrow", "speed", 8)
      applet.page = "made"
      check("it says what somebody's vivarium is given", !!test.find(applet, function(i) { return i && i.visible && i.text === "Made by someone. It is given a picture of your desktop." }), true)
      // how to play is there for the one picked, season too, and not for the plain desktop
      applet.page = "away"; applet.cfg = Object.assign({}, applet.cfg, { pluggedShow: "burrow" })
      function button(t) { return test.find(applet, function(i) { return i && i.visible && i.text === t && i.clicked !== undefined && i.iconSpinning !== undefined }) }
      var how = button("How to play")
      if (how) how.clicked()
      check("how to play is about the one picked", applet.howTo ? applet.howTo.id : "nothing", "burrow")
      check("it has the keys and the goal", !!applet.howTo && applet.howTo.controls.length > 3 && applet.howTo.goal !== "", true)
      if (button("Close")) button("Close").clicked()
      check("Close takes it away", applet.howTo, null)
      check("by season has one", applet.canPlay(applet.sceneFor("auto")), true)
      check("the plain desktop has none", applet.canPlay(applet.sceneFor("wallpaper")), false)
    }
  }
  // the picks have gone through the launcher by now
  Timer {
    interval: 6000; running: true
    onTriggered: { console.log("applet: " + (test.bad ? "FAILED" : "ok")); Qt.quit() }
  }
}
Q
HOME=$T/home XDG_RUNTIME_DIR=$T/run QT_QPA_PLATFORM=offscreen timeout 15 qs -p $T/q > $T/log 2>&1
grep -aoE 'applet: .*' $T/log; grep -q 'applet: ok' $T/log; ok=$?
saved=$(jq -r '.batteryShow + " " + .pluggedShow' $T/home/.config/scenesaver/config.json 2>/dev/null)
[ "$saved" = "none snow" ] || { ok=1; echo "applet: FAILED, saved: $saved, wanted none snow"; }
saved=$(jq -c '.vivariums.burrow' $T/home/.config/scenesaver/config.json 2>/dev/null)
echo "$saved" | jq -e '.speed == 8 and (.set | length) > 0' >/dev/null || { ok=1; echo "applet: FAILED, Burrow's own saved: $saved"; }
[ $ok = 0 ] || grep -aE 'ERROR|WARN' $T/log | tail -8
rm -rf $T; exit $ok
