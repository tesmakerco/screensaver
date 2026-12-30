import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "tesmaker.idlescene"
  ipcTarget: "tesmaker.idlescene"

  readonly property string cli: Quickshell.env("HOME") + "/.local/bin/scenesaver"
  // Until the launcher has answered; the same as its own defaults.
  property var cfg: ({ pluggedShow: "auto", pluggedStart: 5, pluggedLock: 12, pluggedOff: 0, pluggedLit: 900,
    batteryShow: "stock", batteryStart: 2.5, batteryLock: 4.5, batteryOff: 0, batteryLit: 5, batterySleep: 1,
    lockWaits: true, overVideo: false, interactiveMinutes: 5, speed: 1 })
  property var others: []
  // The set of times shown: "plugged" or "battery".
  property string power: "plugged"
  readonly property string show: String(cfg[power + "Show"])
  property bool followPower: false
  property string sceneNow: "snow"
  // The launcher's list of scenes; these two stand in for one too old to send it.
  property var scenes: [
    { id: "snow", label: "Snow", icon: "\uF2DC" },
    { id: "wet", label: "Rain", icon: "\uF043" }
  ]
  readonly property string sceneIcon: {
    for (var i = 0; i < scenes.length; i++) if (scenes[i].id === sceneNow) return scenes[i].icon
    return "\uF2DC"
  }
  property bool sceneRunning: false
  property var pending: []

  readonly property var startStops: [1, 2, 2.5, 3, 4, 5, 7, 10, 15, 20, 30, 45, 60]
  // 0 is never, at the far end of the slider
  readonly property var lateStops: [1, 2, 3, 4, 4.5, 5, 7, 10, 12, 15, 20, 30, 45, 60, 90, 120, 180, 0]
  readonly property var litStops: [5, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 0]
  readonly property var sleepStops: [1, 2, 3, 5, 10, 15, 30, 60, 0]
  readonly property var speedStops: [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16]

  function applyStatus(text) {
    try {
      var data = JSON.parse(text)
      if (data.config) cfg = data.config
      if (data.others) others = data.others
      if (data.pluggedIn !== undefined && followPower) {
        power = data.pluggedIn ? "plugged" : "battery"
        followPower = false
      }
      if (data.scenes && data.scenes.length) scenes = data.scenes
      if (data.sceneNow) sceneNow = data.sceneNow
      if (data.running !== undefined) sceneRunning = data.running
    } catch (e) {}
  }

  function refresh() { run(["status"]) }

  function run(args) {
    if (proc.running) { pending.push(args); return }
    proc.command = [root.cli].concat(args)
    proc.running = true
  }

  function set(key, value) {
    var next = Object.assign({}, cfg)
    next[key] = value
    cfg = next
    run(["set", key, String(value)])
  }

  // Right click: nothing at all when plugged in, and back to what it was.
  property string lastShow: "auto"
  function toggleShow() {
    var now = String(cfg.pluggedShow)
    if (now !== "none") lastShow = now
    set("pluggedShow", now === "none" ? lastShow : "none")
  }

  function startScene(name) {
    root.close()
    if (name === "stock") {
      starter.command = ["bash", "-lc", "sleep 0.4; exec omarchy-launch-screensaver force"]
      starter.running = true
      return
    }
    starter.command = ["bash", "-c", "sleep 0.4; exec \"$0\" start \"$1\"", root.cli, name]
    starter.running = true
  }

  function showLabel(id) {
    var all = scenes.concat(others)
    for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i].label
    return "Scene"
  }

  // The stop closest to a value; never (0) only for 0 itself.
  function stopIndex(stops, value) {
    var best = 0, gap = 1e9
    for (var i = 0; i < stops.length; i++) {
      var g = (stops[i] === 0) !== (Number(value) === 0) ? 1e8 : Math.abs(stops[i] - Number(value))
      if (g < gap) { gap = g; best = i }
    }
    return best
  }

  function minutesText(m) {
    m = Number(m)
    if (m >= 60) return (m / 60) + " h"
    var seconds = Math.round(m * 60) % 60
    return seconds === 0 || seconds === 30 ? m + " min" : Math.floor(m) + " min " + seconds + " s"
  }

  function secondsText(s) { return Number(s) < 60 ? s + " s" : minutesText(s / 60) }

  // What these times add up to, in the order it happens. All but two count from the last
  // touch: the lock screen goes dark, and on battery it sleeps, that long after the lock.
  function summary() {
    var start = Number(cfg[power + "Start"]), lock = Number(cfg[power + "Lock"]), off = Number(cfg[power + "Off"])
    var up = show !== "none" && !(lock > 0 && lock <= start) && !(off > 0 && off <= start)
    var steps = []
    if (up) steps.push([start, showLabel(show) + " at " + minutesText(start)])
    var waits = up && cfg.lockWaits && show !== "stock"
    if (lock > 0) {
      steps.push([lock, waits ? "password needed from " + minutesText(lock) : "locks at " + minutesText(lock)])
    }
    // a scene that keeps playing locks when the screen goes off, if the lock was due
    var locked = lock <= 0 ? 0 : !waits ? lock : off > 0 ? Math.max(lock, off) : 0
    var lit = Number(cfg[power + "Lit"]), sleep = power === "battery" ? Number(cfg.batterySleep) : 0
    var dark = locked > 0 && lit > 0 ? locked + lit / 60 : 0
    if (off > 0 && !(dark > 0 && dark < off)) dark = off
    if (dark > 0) steps.push([dark, "screen off at " + minutesText(dark)])
    if (locked > 0 && sleep > 0) steps.push([locked + sleep, "sleeps at " + minutesText(locked + sleep)])
    steps.sort(function(a, b) { return a[0] - b[0] })
    var words = steps.map(function(s) { return s[1] }).join(", ")
    if (!words) return "Nothing happens when you walk away."
    if (show !== "none" && !up) words += ". The screensaver never gets its turn"
    if (lock === 0) words += ". Never locks by itself"
    return "After your last touch: " + words + "."
  }

  function speedLabel() {
    var v = Number(cfg.speed)
    var full = Math.round(20 / v * 2) / 2
    return v + "×  ·  full in about " + (v > 10 ? Math.round(1200 / v / 5) * 5 + " s" : full + " min")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: {
    if (!opened) return
    followPower = true      // open on the times that count now
    refresh()
  }
  Component.onCompleted: refresh()

  Process {
    id: proc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.applyStatus(text) }
    onExited: {
      if (root.pending.length) {
        var next = root.pending.shift()
        Qt.callLater(function() { root.run(next) })
      } else if (command.length > 1 && command[1] === "set") Qt.callLater(root.refresh)
    }
  }
  Process { id: starter }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.sceneIcon
    opacity: String(root.cfg.pluggedShow) !== "none" ? 1 : 0.45
    tooltipText: ""
    onPressed: function(b) {
      if (b === Qt.RightButton) root.toggleShow()
      else if (b === Qt.MiddleButton) root.startScene("auto")
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        Text {
          text: "Screensaver and lock"
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.title
          font.bold: true
        }

        ButtonGroup {
          options: [{ value: "plugged", label: "Plugged in" }, { value: "battery", label: "On battery" }]
          value: root.power
          focusable: false
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          fontSize: Style.font.bodySmall
          onChanged: function(v) { root.power = v }
        }

        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          text: root.summary()
          color: root.bar.foreground
          opacity: 0.6
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Dropdown {
          id: showPick
          width: parent.width
          showLabel: false
          value: root.show
          options: root.scenes.map(function(s) { return { value: s.id, label: s.label } })
            .concat([{ value: "auto", label: "By season (snow in winter)" }])
            .concat(root.others.map(function(s) { return { value: s.id, label: s.label } }))
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          // Picking writes the menu's own value and so cuts it off from ours: without
          // tying it again, both tabs show the last pick, whatever is saved for them.
          onChanged: function(v) {
            root.set(root.power + "Show", v)
            showPick.value = Qt.binding(function() { return root.show })
          }
        }

        StopRow {
          visible: root.show !== "none"
          label: "Starts after"
          stops: root.startStops
          setting: root.power + "Start"
        }
        StopRow {
          label: "Locks after"
          stops: root.lateStops
          setting: root.power + "Lock"
        }
        StopRow {
          label: "Screen off after"
          stops: root.lateStops
          setting: root.power + "Off"
        }
        StopRow {
          label: "Lock screen stays lit"
          stops: root.litStops
          setting: root.power + "Lit"
          seconds: true
          never: "always"
        }
        StopRow {
          visible: root.power === "battery"
          label: "Sleeps after locking"
          stops: root.sleepStops
          setting: "batterySleep"
        }

        PanelSeparator { foreground: root.bar.foreground }

        PanelSectionHeader { text: "SCENES, BATTERY AND PLUGGED IN"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

        SwitchRow {
          setting: "overVideo"
          text: "Start even while a video plays, around its window"
        }
        SwitchRow {
          setting: "lockWaits"
          text: checked ? "Keeps playing until I'm back, then asks for the password"
            : "Stops for the lock screen when it is time to lock"
        }

        SliderRow {
          label: "Speed"
          valueText: root.speedLabel()
          minimum: 0
          maximum: root.speedStops.length - 1
          step: 1
          ticks: root.speedStops.length
          value: root.stopIndex(root.speedStops, root.cfg.speed)
          onPicked: function(v) { root.set("speed", root.speedStops[Math.round(v)]) }
        }

        SliderRow {
          label: "Turns interactive"
          valueText: Number(root.cfg.interactiveMinutes) === 0 ? "right away" : root.cfg.interactiveMinutes + " min in"
          minimum: 0
          maximum: 30
          step: 1
          value: Number(root.cfg.interactiveMinutes)
          onPicked: function(v) { root.set("interactiveMinutes", Math.round(v)) }
        }

        PanelSeparator { visible: root.show !== "none"; foreground: root.bar.foreground }

        Button {
          width: parent.width
          visible: root.show !== "none"
          iconText: root.sceneIcon
          iconSize: Style.font.title
          text: "Start now"
          fontSize: Style.font.bodySmall
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          onClicked: root.startScene(root.show)
        }
      }
    }
  }

  component SwitchRow: Item {
    id: switchRow
    property string setting: ""
    property alias text: switchText.text
    readonly property bool checked: root.cfg[setting] === true
    width: parent.width
    implicitHeight: Math.max(switchText.implicitHeight, toggle.implicitHeight)
    Text {
      id: switchText
      anchors.left: parent.left
      anchors.right: toggle.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      wrapMode: Text.WordWrap
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    ToggleSwitch {
      id: toggle
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: switchRow.checked
      foreground: root.bar.foreground
      onToggled: root.set(switchRow.setting, !switchRow.checked)
    }
  }

  // A time in minutes (or seconds), on a slider of fixed stops.
  component StopRow: SliderRow {
    property var stops: []
    property string setting: ""
    property bool seconds: false
    property string never: "never"
    readonly property real now: Number(root.cfg[setting])
    valueText: now === 0 ? never : (seconds ? root.secondsText(now) : root.minutesText(now))
    minimum: 0
    maximum: stops.length - 1
    step: 1
    value: root.stopIndex(stops, now)
    onPicked: function(v) { root.set(setting, stops[Math.round(v)]) }
  }

  component SliderRow: Column {
    id: row
    property string label: ""
    property string valueText: ""
    property real minimum: 0
    property real maximum: 1
    property real step: 1
    property int ticks: 0
    property real value: 0
    signal picked(real v)

    width: parent.width
    spacing: Style.space(4)

    Item {
      width: parent.width
      implicitHeight: Math.max(nameText.implicitHeight, valueLabel.implicitHeight)
      Text {
        id: nameText
        text: row.label
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        id: valueLabel
        anchors.right: parent.right
        text: row.valueText
        color: root.bar.foreground
        opacity: 0.6
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }

    Item {
      width: parent.width
      implicitHeight: Style.spacing.controlHeight * 0.7
      PanelSlider {
        bar: root.bar
        anchors.fill: parent
        anchors.leftMargin: Style.space(6)
        anchors.rightMargin: Style.space(6)
        minimum: row.minimum
        maximum: row.maximum
        step: row.step
        integer: true
        tickCount: row.ticks
        value: row.value
        onReleased: function(v) { row.picked(v) }
      }
    }
  }
}
