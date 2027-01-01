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
  // Which page is up: "away", "walls" (all of them), or a vivarium's id.
  property string page: "away"
  property var broken: []
  property string guide: ""
  property string folder: ""

  readonly property var startStops: [1, 2, 2.5, 3, 4, 5, 7, 10, 15, 20, 30, 45, 60]
  // 0 is never, at the far end of the slider
  readonly property var lateStops: [1, 2, 3, 4, 4.5, 5, 7, 10, 12, 15, 20, 30, 45, 60, 90, 120, 180, 0]
  readonly property var litStops: [5, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 0]
  readonly property var sleepStops: [1, 2, 3, 5, 10, 15, 30, 60, 0]
  readonly property var speedStops: [16, 12, 8, 6, 4, 3, 2, 1.5, 1, 0.75, 0.5, 0.25]   // quickest first
  readonly property var playStops: [0, 1, 2, 3, 5, 7, 10, 15, 20, 30]

  function applyStatus(text) {
    try {
      if (pending.length) return      // an older answer: what was picked since is still on its way
      var data = JSON.parse(text)
      if (data.broken) broken = data.broken
      if (data.guide) guide = data.guide
      if (data.folder) folder = data.folder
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
    return id === "auto" ? "By season" : id === "shuffle" ? "A different one each time" : "Wallpaper"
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

  function nearest(stops, value) {
    var best = 0
    for (var i = 1; i < stops.length; i++) if (Math.abs(stops[i] - value) < Math.abs(stops[best] - value)) best = i
    return best
  }

  function minutesText(m) {
    m = Number(m)
    if (m >= 60) return (m / 60) + " h"
    var seconds = Math.round(m * 60) % 60
    return seconds === 0 || seconds === 30 ? m + " min" : Math.floor(m) + " min " + seconds + " s"
  }

  function secondsText(s) { return Number(s) < 60 ? s + " s" : minutesText(s / 60) }

  // What these times add up to, in the order it happens: [[minutes, what], ...]. All but
  // two count from the last touch: the lock screen goes dark, and on battery it sleeps,
  // that long after the lock.
  function steps() {
    var start = Number(cfg[power + "Start"]), lock = Number(cfg[power + "Lock"]), off = Number(cfg[power + "Off"])
    var up = comesUp(), out = []
    if (up) out.push([start, show === "auto" || show === "shuffle" ? "A vivarium comes up" : showLabel(show) + " comes up"])
    var waits = up && cfg.lockWaits && show !== "stock"
    if (lock > 0) out.push([lock, waits ? "Password needed to get back in" : "Locks"])
    // one that keeps playing locks when the screen goes off, if the lock was due
    var locked = lock <= 0 ? 0 : !waits ? lock : off > 0 ? Math.max(lock, off) : 0
    var lit = Number(cfg[power + "Lit"]), sleep = power === "battery" ? Number(cfg.batterySleep) : 0
    var dark = locked > 0 && lit > 0 ? locked + lit / 60 : 0
    if (off > 0 && !(dark > 0 && dark < off)) dark = off
    if (dark > 0) out.push([dark, "Screen goes dark"])
    if (locked > 0 && sleep > 0) out.push([locked + sleep, "Goes to sleep"])
    return out.sort(function(a, b) { return a[0] - b[0] })
  }

  // false when the lock or the dark screen gets there first
  function comesUp() {
    var start = Number(cfg[power + "Start"]), lock = Number(cfg[power + "Lock"]), off = Number(cfg[power + "Off"])
    return show !== "none" && !(lock > 0 && lock <= start) && !(off > 0 && off <= start)
  }

  // What is worth knowing about them, or nothing.
  function warning() {
    var said = []
    if (show !== "none" && !comesUp()) said.push("The vivarium never gets its turn: something else comes first.")
    if (Number(cfg[power + "Lock"]) === 0) said.push("It never asks for your password by itself.")
    return said.join(" ")
  }

  function takesText(speed) {
    var v = Number(speed), full = Math.round(20 / v * 2) / 2
    return v > 10 ? "about " + Math.round(1200 / v / 5) * 5 + " s" : "about " + full + " min"
  }
  function playText(m) { return Number(m) === 0 ? "right away" : m + " min" }

  // ---- vivariums
  readonly property var chosen: {
    for (var i = 0; i < scenes.length; i++) if (scenes[i].id === page) return scenes[i]
    return null
  }
  property bool more: false
  onPageChanged: { more = false; howTo = null; flick.contentY = 0 }

  // Shown at once; the launcher's answer then puts it right if it thought otherwise.
  function tune(id, key, value) {
    scenes = scenes.map(function(w) {
      if (w.id !== id) return w
      var values = Object.assign({}, w.values), own = Object.assign({}, w.own)
      if (key === "speed" || key === "interactiveMinutes") { if (value === undefined) delete own[key]; else own[key] = value }
      else values[key] = value
      return Object.assign({}, w, { values: values, own: own })
    })
    run(["tune", id, key].concat(value === undefined ? [] : [Array.isArray(value) ? JSON.stringify(value) : String(value)]))
  }
  function usedFor(id) {
    var on = []
    if (cfg.pluggedShow === id) on.push("plugged in")
    if (cfg.batteryShow === id) on.push("on battery")
    return on.join(" and ")
  }
  readonly property string agentLine: "Read " + guide + " and make me a vivarium: "

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: {
    howTo = null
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
  // For an agent, or to look at: nothing here waits for it.
  Process { id: helper }
  // ---- how to play: a card over the page
  property var howTo: null          // the vivarium it is about
  property bool howToAny: false     // any of them may come up: the card lets you pick
  function canPlay(w) { return !!w && (w.uses || []).indexOf("play") >= 0 && (w.controls || []).length > 0 }
  // The one a pick stands for: itself, or this month's.
  function sceneFor(id) {
    var month = new Date().getMonth() + 1
    for (var i = 0; i < scenes.length; i++) if (scenes[i].id === id || (id === "auto" && (scenes[i].months || []).indexOf(month) >= 0)) return scenes[i]
    return id === "shuffle" ? scenes.filter(canPlay)[0] || null : null
  }
  function showHowTo(w, any) { howToAny = any === true; howTo = w }

  function hand(args) { helper.running = false; helper.command = args; helper.running = true }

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
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.howTo ? root.howTo = null : root.page === "away" || root.page === "walls" ? root.close() : root.page = "walls"
      onTabRequested: function(direction) { root.switchPanel(direction) }

      // longer than the screen: it scrolls
      Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive
        function by(d) { contentY = Math.max(0, Math.min(contentHeight - height, contentY - d)) }

        Column {
          id: column
          width: parent.width - (flick.interactive ? Style.space(10) : 0)
          spacing: Style.space(12)

          Words { text: "Desktoporama"; font.bold: true; font.pixelSize: Style.font.title }
          ButtonGroup {
            options: [{ value: "away", label: "When I'm away" }, { value: "walls", label: "Vivariums" }]
            value: root.page === "away" ? "away" : "walls"
            focusable: false
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            fontSize: Style.font.body
            onChanged: function(v) { root.page = v }
          }

          Loader { width: parent.width; active: root.page === "away"; visible: active; sourceComponent: awayPage }
          Loader { width: parent.width; active: root.page === "walls"; visible: active; sourceComponent: wallsPage }
          Loader { width: parent.width; active: root.chosen !== null; visible: active; sourceComponent: onePage }
        }
      }
      Rectangle {
        visible: flick.interactive
        anchors.right: parent.right
        width: Style.space(3); radius: width / 2
        color: root.bar.foreground; opacity: 0.35
        height: Math.max(Style.space(24), flick.height * flick.height / Math.max(1, flick.contentHeight))
        y: (flick.height - height) * flick.contentY / Math.max(1, flick.contentHeight - flick.height)
      }

      Loader { anchors.fill: parent; active: root.howTo !== null; sourceComponent: howToCard }
    }
  }

  // ---- when I'm away: what happens, and when ------------------------------------------
  Component {
    id: awayPage
    Column {
      spacing: Style.space(12)

      ButtonGroup {
        options: [{ value: "plugged", label: "Plugged in" }, { value: "battery", label: "On battery" }]
        value: root.power
        focusable: false
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        fontSize: Style.font.bodySmall
        onChanged: function(v) { root.power = v }
      }

      // the times below, added up
      Rectangle {
        width: parent.width
        implicitHeight: sums.implicitHeight + Style.space(20)
        color: Style.normalFillFor(root.bar.foreground, root.bar.foreground)
        radius: Style.cornerRadius
        Column {
          id: sums
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(5)
          Small { text: root.steps().length ? "After you stop touching it:" : "Nothing happens when you walk away." }
          Repeater {
            model: root.steps()
            Item {
              required property var modelData
              width: sums.width
              implicitHeight: what.implicitHeight
              Words { id: when; width: Style.space(84); text: root.minutesText(modelData[0]); font.bold: true }
              Words { id: what; anchors.left: when.right; anchors.right: parent.right; text: modelData[1] }
            }
          }
          Small { visible: text !== ""; text: root.warning() }
        }
      }

      Words { text: "What comes up" }
      Dropdown {
        id: showPick
        width: parent.width
        showLabel: false
        value: root.show
        options: root.scenes.map(function(s) { return { value: s.id, label: s.label } })
          .concat([{ value: "shuffle", label: "A different one each time" }, { value: "auto", label: "By season (snow in winter)" }])
          .concat(root.others.map(function(s) { return { value: s.id, label: s.id === "wallpaper" ? "Just my desktop picture" : s.label } }))
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        // Picking writes the menu's own value and so cuts it off from ours: without
        // tying it again, both tabs show the last pick, whatever is saved for them.
        onChanged: function(v) {
          root.set(root.power + "Show", v)
          showPick.value = Qt.binding(function() { return root.show })
        }
      }
      Flow {
        width: parent.width
        spacing: Style.space(8)
        visible: root.show !== "none"
        Plain { text: "Try it now"; onClicked: root.startScene(root.show) }
        Plain { visible: root.canPlay(root.sceneFor(root.show)); text: "How to play"; onClicked: root.showHowTo(root.sceneFor(root.show), root.show === "shuffle") }
        Plain {
          visible: root.scenes.some(function(w) { return w.id === root.show })
          text: root.showLabel(root.show) + "'s settings"
          onClicked: root.page = root.show
        }
      }

      StopRow {
        visible: root.show !== "none"
        label: "Comes up after"
        stops: root.startStops
        setting: root.power + "Start"
      }
      StopRow {
        label: "Password needed after"
        stops: root.lateStops
        setting: root.power + "Lock"
      }
      StopRow {
        label: "Screen goes dark after"
        note: Number(root.cfg[root.power + "Off"]) === 0 && Number(root.cfg[root.power + "Lock"]) > 0 && Number(root.cfg[root.power + "Lit"]) > 0 ? "While it isn't locked. Once it is, the next one counts." : ""
        stops: root.lateStops
        setting: root.power + "Off"
      }
      StopRow {
        label: "Once locked, dark after"
        note: "How long the lock screen itself stays lit."
        stops: root.litStops
        setting: root.power + "Lit"
        seconds: true
      }
      StopRow {
        visible: root.power === "battery"
        label: "Once locked, sleeps after"
        stops: root.sleepStops
        setting: "batterySleep"
      }

      PanelSeparator { foreground: root.bar.foreground }
      PanelSectionHeader { text: "PLUGGED IN AND ON BATTERY"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

      SwitchRow {
        setting: "overVideo"
        flip: true
        text: "Leave films alone"
        note: checked ? "Nothing comes up or locks while one plays." : "It comes up around the film's window. One that fills the screen is still left alone."
      }
      SwitchRow {
        setting: "lockWaits"
        text: "Keep playing until I'm back"
        note: checked ? "Past the password time, leaving it takes you to the lock screen." : "It makes way for the lock screen at the password time."
      }
    }
  }

  // ---- all the vivariums --------------------------------------------------------------
  Component {
    id: wallsPage
    Column {
      spacing: Style.space(10)

      Repeater {
        model: root.scenes
        Rectangle {
          id: tile
          required property var modelData
          width: parent.width
          implicitHeight: Math.max(Style.space(76), said.implicitHeight + Style.space(14))
          radius: Style.cornerRadius
          color: over.containsMouse ? Style.hoverFillFor(root.bar.foreground, root.bar.foreground) : Style.normalFillFor(root.bar.foreground, root.bar.foreground)
          Picture { id: shot; of: tile.modelData; width: Style.space(118); height: parent.height }
          Column {
            id: said
            z: 1        // its link is above the tile's own click
            anchors.left: shot.right; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(8)
            spacing: Style.space(2)
            Item {
              width: parent.width; implicitHeight: title.implicitHeight
              Words { id: title; text: tile.modelData.label; font.bold: true }
              Small { anchors.right: parent.right; anchors.baseline: title.baseline; width: implicitWidth; text: root.usedFor(tile.modelData.id) }
            }
            Small { text: tile.modelData.about || "" }
            Words {
              visible: root.canPlay(tile.modelData)
              width: implicitWidth
              text: "How to play"
              font.underline: true
              opacity: link.containsMouse ? 1 : 0.85
              MouseArea { id: link; anchors.fill: parent; anchors.margins: -Style.space(3); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.showHowTo(tile.modelData) }
            }
          }
          MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.page = tile.modelData.id }
        }
      }

      Repeater {
        model: root.broken
        Small { required property var modelData; width: parent.width; text: modelData.id + " can't be used: " + modelData.problem }
      }

      PanelSeparator { foreground: root.bar.foreground }
      PanelSectionHeader { text: "EVERY VIVARIUM, UNLESS ITS OWN PAGE SAYS OTHERWISE"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
      DialRow { dial: "speed" }
      DialRow { dial: "interactiveMinutes" }

      PanelSeparator { foreground: root.bar.foreground }
      PanelSectionHeader { text: "MAKE YOUR OWN"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
      Small { text: "Write one yourself, or give an agent the line below and say what you want. New ones show up here." }
      Flow {
        width: parent.width
        spacing: Style.space(8)
        Plain { id: copier; text: "Copy the line for an agent"; onClicked: { root.hand(["wl-copy", root.agentLine]); text = "Copied"; copied.restart() } Timer { id: copied; interval: 2000; onTriggered: copier.text = "Copy the line for an agent" } }
        Plain { text: "Open the guide"; onClicked: { root.close(); root.hand(["xdg-open", root.guide]) } }
      }
    }
  }

  // ---- one vivarium -------------------------------------------------------------------
  Component {
    id: onePage
    Column {
      id: one
      readonly property var w: root.chosen || ({ id: "", settings: [], looks: [], values: {}, own: {}, controls: [] })
      readonly property var uses: w.uses || []
      readonly property var settings: w.settings || []
      spacing: Style.space(12)

      Plain { text: "\u2039 All vivariums"; bordered: false; onClicked: root.page = "walls" }
      Picture { of: one.w; width: parent.width; height: width * 0.4 }
      Column {
        width: parent.width
        spacing: Style.space(4)
        Words { text: one.w.label || ""; font.bold: true; font.pixelSize: Style.font.title }
        Small { text: one.w.about || "" }
        Small { visible: one.w.mine === true; text: "Made by " + (one.w.by || "you") + ". " + ({ picture: "It is given a picture of your desktop.", shapes: "It is told where your words and windows are, not what they say." }[one.w.sees] || "It is told nothing about your desktop.") }
      }

      Flow {
        width: parent.width
        spacing: Style.space(8)
        Plain { text: "Try it now"; onClicked: root.startScene(one.w.id) }
        Plain { visible: root.canPlay(one.w); text: "How to play"; onClicked: root.showHowTo(one.w) }
      }
      Flow {
        width: parent.width
        spacing: Style.space(8)
        Plain { text: root.cfg.pluggedShow === one.w.id ? "\u2713 Plugged in" : "Use plugged in"; selected: root.cfg.pluggedShow === one.w.id; onClicked: root.set("pluggedShow", one.w.id) }
        Plain { text: root.cfg.batteryShow === one.w.id ? "\u2713 On battery" : "Use on battery"; selected: root.cfg.batteryShow === one.w.id; onClicked: root.set("batteryShow", one.w.id) }
      }

      Words { visible: looks.visible; text: "Looks" }
      Flow {
        id: looks
        width: parent.width
        spacing: Style.space(8)
        visible: (one.w.looks || []).length > 0
        Plain { text: "Normal"; selected: one.w.look === ""; onClicked: root.run(["look", one.w.id]) }
        Repeater {
          model: one.w.looks || []
          Plain { required property var modelData; text: modelData.name; selected: one.w.look === modelData.name; onClicked: root.run(["look", one.w.id, modelData.name]) }
        }
        Plain { visible: one.w.look === null; text: "Your own mix"; selected: true }
      }

      PanelSeparator { visible: one.settings.length > 0; foreground: root.bar.foreground }
      Repeater {
        model: root.more ? one.settings.length : Math.min(6, one.settings.length)
        SettingRow { required property int index; s: one.settings[index]; of: one.w.id; now: (one.w.values || {})[s.id] }
      }
      Plain { visible: !root.more && one.settings.length > 6; text: (one.settings.length - 6) + " more"; onClicked: root.more = true }

      PanelSeparator { visible: one.uses.length > 0; foreground: root.bar.foreground }
      DialRow { visible: one.uses.indexOf("takeover") >= 0; dial: "speed"; of: one.w }
      DialRow { visible: one.uses.indexOf("play") >= 0; dial: "interactiveMinutes"; of: one.w }

      Plain {
        visible: one.w.look !== "" || Object.keys(one.w.own || {}).length > 0
        text: "Put everything back to normal"
        onClicked: root.run(["tune", one.w.id])
      }
    }
  }

  // ---- how to play ---------------------------------------------------------------------
  Component {
    id: howToCard
    Rectangle {
      id: how
      readonly property var w: root.howTo || ({ controls: [], tips: [] })
      readonly property real after: Number((w.own || {}).interactiveMinutes !== undefined ? w.own.interactiveMinutes : root.cfg.interactiveMinutes)
      readonly property color under: Color.popups ? Color.popups.background : root.bar.background
      readonly property color solid: Qt.rgba(under.r, under.g, under.b, 1)
      color: Qt.rgba(solid.r, solid.g, solid.b, 0.8)
      MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.howTo = null; onWheel: function(wheel) { wheel.accepted = true } }
      Rectangle {
        width: parent.width
        height: Math.min(parent.height, lines.implicitHeight + Style.space(28))
        y: Math.max(0, Math.min(Style.space(60), parent.height - height))
        color: how.solid
        border.color: root.bar.foreground; border.width: 1
        radius: Style.cornerRadius
        MouseArea { anchors.fill: parent }        // a click on the card leaves it up
        Flickable {
          anchors.fill: parent; anchors.margins: Style.space(14)
          contentHeight: lines.implicitHeight
          interactive: contentHeight > height + 1
          boundsBehavior: Flickable.StopAtBounds
          clip: interactive
          Column {
            id: lines
            width: parent.width
            spacing: Style.space(10)
            Item {
              width: parent.width; implicitHeight: shut.implicitHeight
              Words { anchors.verticalCenter: parent.verticalCenter; text: "How to play " + (how.w.label || ""); font.bold: true; font.pixelSize: Style.font.body }
              Plain { id: shut; anchors.right: parent.right; text: "Close"; onClicked: root.howTo = null }
            }
            Flow {
              width: parent.width
              spacing: Style.space(8)
              visible: root.howToAny
              Repeater {
                model: root.howToAny ? root.scenes.filter(root.canPlay) : []
                Plain { required property var modelData; text: modelData.label; selected: modelData.id === how.w.id; onClicked: root.howTo = modelData }
              }
            }
            Words { visible: text !== ""; text: how.w.goal || "" }
            Column {
              width: parent.width
              spacing: Style.space(4)
              Repeater {
                model: how.w.controls || []
                Item {
                  required property var modelData
                  width: lines.width
                  implicitHeight: Math.max(keys.implicitHeight, does.implicitHeight)
                  Words { id: keys; width: Style.space(104); text: modelData[0]; font.bold: true }
                  Words { id: does; anchors.left: keys.right; anchors.right: parent.right; text: modelData[1] }
                }
              }
              Item {
                width: lines.width; implicitHeight: esc.implicitHeight
                Words { id: esc; width: Style.space(104); text: "Esc"; font.bold: true }
                Words { anchors.left: esc.right; anchors.right: parent.right; text: "leave" }
              }
            }
            Column {
              width: parent.width
              spacing: Style.space(4)
              visible: (how.w.tips || []).length > 0
              Repeater {
                model: how.w.tips || []
                Item {
                  required property var modelData
                  width: lines.width; implicitHeight: tip.implicitHeight
                  Words { text: "\u2022"; width: Style.space(12) }
                  Words { id: tip; x: Style.space(12); width: parent.width - x; text: modelData }
                }
              }
            }
            PanelSeparator { foreground: root.bar.foreground }
            Small { text: "Try it now lets you play right away." + (how.after > 0 ? " When it comes up by itself, any touch ends it for the first " + how.after + " min. After that you can play." : " So does one that comes up by itself.") }
          }
        }
      }
    }
  }

  component Words: Text {
    width: parent ? parent.width : implicitWidth
    wrapMode: Text.WordWrap
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
  component Small: Words { opacity: 0.62 }
  component Plain: Button {
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
    fontSize: Style.font.bodySmall
    bordered: true
  }

  // A vivarium's picture, or its icon on a plain tile.
  component Picture: Rectangle {
    id: picture
    property var of: null
    color: Style.normalFillFor(root.bar.foreground, root.bar.foreground)
    radius: Style.cornerRadius
    clip: true
    Text {
      anchors.centerIn: parent
      visible: image.status !== Image.Ready
      text: picture.of && picture.of.icon ? picture.of.icon : ""
      color: root.bar.foreground; opacity: 0.5
      font.family: root.bar.fontFamily
      font.pixelSize: parent.height * 0.4
    }
    Image {
      id: image
      anchors.fill: parent
      asynchronous: true
      fillMode: Image.PreserveAspectCrop
      sourceSize.width: 800
      source: picture.of && picture.of.preview ? "file://" + picture.of.preview.split("/").map(encodeURIComponent).join("/") : ""
    }
  }

  // Something set once for all of them, that a vivarium's own page can set for itself.
  component DialRow: Column {
    id: dialRow
    property string dial: "speed"
    property var of: null
    readonly property bool own: of !== null && (of.own || {})[dial] !== undefined
    readonly property real now: own ? of.own[dial] : Number(root.cfg[dial])
    readonly property var stops: dial === "speed" ? root.speedStops : root.playStops
    width: parent.width
    spacing: Style.space(4)
    SliderRow {
      readonly property string pace: dialRow.of && dialRow.of.pace ? dialRow.of.pace : ""
      label: dialRow.dial === "speed" ? pace || "Takes over your screen in" : "You can play after"
      note: dialRow.of !== null ? "" : dialRow.dial === "speed" ? "Never changes how fast anyone moves in a game." : "Before that, any touch ends it. Started by hand, you can play right away."
      valueText: dialRow.dial === "speed" ? pace ? dialRow.now + "×" : root.takesText(dialRow.now) : root.playText(dialRow.now)
      minimum: 0
      maximum: dialRow.stops.length - 1
      step: 1
      value: dialRow.dial === "speed" ? root.nearest(dialRow.stops, dialRow.now) : root.stopIndex(dialRow.stops, dialRow.now)
      onPicked: function(v) { var to = dialRow.stops[Math.round(v)]; if (dialRow.of) root.tune(dialRow.of.id, dialRow.dial, to); else root.set(dialRow.dial, to) }
    }
    Item {
      visible: dialRow.of !== null
      width: parent.width
      implicitHeight: same.implicitHeight
      Small { id: same; text: dialRow.own ? "Only here." : "Same as every vivarium."; width: implicitWidth }
      Small {
        visible: dialRow.own
        anchors.right: parent.right
        width: implicitWidth; opacity: 1; font.underline: true
        text: "Same as the others"
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.tune(dialRow.of.id, dialRow.dial, undefined) }
      }
    }
  }

  // One of a vivarium's own settings, whichever kind it is.
  component SettingRow: Loader {
    id: setting
    property var s: ({})
    property string of: ""
    property var now
    function pick(v) { root.tune(of, s.id, v) }
    width: parent.width
    sourceComponent: s.type === "switch" ? switchKind : s.type === "slider" ? sliderKind : s.type === "text" ? textKind : s.type === "colour" ? colourKind : optionKind

    Component {
      id: switchKind
      Flip { text: setting.s.name; note: setting.s.note || ""; checked: setting.now === true; onToggled: setting.pick(!checked) }
    }
    Component {
      id: sliderKind
      SliderRow {
        label: setting.s.name
        note: setting.s.note || ""
        readonly property real each: setting.s.step || 1
        valueText: setting.now + (setting.s.unit === "%" ? "%" : setting.s.unit ? " " + setting.s.unit : "")
        minimum: 0
        maximum: Math.ceil((setting.s.max - setting.s.min) / each - 1e-6)
        step: 1
        value: (Number(setting.now) - setting.s.min) / each
        onPicked: function(v) { setting.pick(Math.round(Math.min(setting.s.max, setting.s.min + Math.round(v) * each) * 1e6) / 1e6) }
      }
    }
    Component {
      id: optionKind     // one of several, or any of several
      Column {
        spacing: Style.space(5)
        readonly property bool many: setting.s.type === "many"
        Words { text: setting.s.name }
        Flow {
          width: parent.width
          spacing: Style.space(6)
          Repeater {
            model: setting.s.options || []
            Plain {
              required property var modelData
              readonly property bool on: many ? (setting.now || []).indexOf(modelData.value) >= 0 : setting.now === modelData.value
              text: (many && on ? "\u2713 " : "") + modelData.label
              selected: on
              onClicked: {
                if (!many) { setting.pick(modelData.value); return }
                var left = (setting.now || []).filter(function(v) { return v !== modelData.value })
                if (!on) left.push(modelData.value)
                if (left.length >= (setting.s.least || 0)) setting.pick(left)
              }
            }
          }
        }
        Small { visible: text !== ""; text: setting.s.note || "" }
      }
    }
    Component {
      id: colourKind
      Column {
        spacing: Style.space(6)
        Words { text: setting.s.name }
        Row {
          spacing: Style.space(6)
          Repeater {
            // its own colour first, then a few that suit most things
            model: [setting.s["default"]].concat(["#ffffff", "#ff8a3c", "#e0524a", "#e070c0", "#8a7bf0", "#4aa8f0", "#4ac99b", "#a8d84a", "#f0cf4a"].filter(function(c) { return c !== setting.s["default"] }))
            Rectangle {
              required property string modelData
              width: Style.space(22); height: width; radius: Style.cornerRadius > 0 ? width / 2 : 0
              color: modelData
              border.width: setting.now === modelData ? Style.space(3) : 1
              border.color: setting.now === modelData ? root.bar.foreground : Qt.rgba(1, 1, 1, 0.2)
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setting.pick(parent.modelData) }
            }
          }
          TextField {
            width: Style.space(84)
            text: setting.now || ""
            onEditingFinished: if (/^#[0-9a-fA-F]{6}$/.test(text)) { if (text !== setting.now) setting.pick(text) } else text = setting.now
          }
        }
        Small { visible: text !== ""; text: setting.s.note || "" }
      }
    }
    Component {
      id: textKind
      Column {
        spacing: Style.space(5)
        Words { text: setting.s.name }
        TextField { width: parent.width; text: setting.now || ""; maximumLength: setting.s.longest || 40; onEditingFinished: if (text !== setting.now) setting.pick(text) }
        Small { visible: text !== ""; text: setting.s.note || "" }
      }
    }
  }

  component SwitchRow: Flip {
    property string setting: ""
    property bool flip: false       // on here is off in the settings
    checked: (root.cfg[setting] === true) !== flip
    onToggled: root.set(setting, root.cfg[setting] !== true)
  }

  component Flip: Item {
    id: switchRow
    property string text: ""
    property string note: ""
    property bool checked: false
    signal toggled()
    width: parent.width
    implicitHeight: Math.max(said.implicitHeight, toggle.implicitHeight)
    Column {
      id: said
      anchors.left: parent.left; anchors.right: toggle.left; anchors.verticalCenter: parent.verticalCenter
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(2)
      Words { text: switchRow.text }
      Small { visible: text !== ""; text: switchRow.note }
    }
    ToggleSwitch {
      id: toggle
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: switchRow.checked
      foreground: root.bar.foreground
      onToggled: switchRow.toggled()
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
    property string note: ""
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
        textFormat: Text.PlainText
        text: row.label
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        id: valueLabel
        textFormat: Text.PlainText
        anchors.right: parent.right
        text: row.valueText
        color: root.bar.foreground
        opacity: 0.75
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
      // the wheel scrolls the page; it must not change whatever passes under it
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: function(wheel) { if (flick.interactive) flick.by(wheel.angleDelta.y) } }
    }
    Small { visible: text !== ""; text: row.note }
  }
}
