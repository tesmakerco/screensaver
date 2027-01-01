import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
  id: root

  readonly property string dir: Quickshell.env("SCENESAVER_DIR") || ""
  // Test mode: click-through, no keyboard grab, never locks.
  readonly property bool test: Quickshell.env("SCENESAVER_TEST") === "1"
  readonly property string only: Quickshell.env("SCENESAVER_ONLY") || ""
  readonly property string saves: test ? "" : Quickshell.env("SCENESAVER_SAVES") || ""
  // Time multiplier, for looking at a later stage without waiting.
  readonly property real warp: Number(Quickshell.env("SCENESAVER_WARP")) || 1
  readonly property var info: JSON.parse(sceneFile.text() || "{}")
  readonly property var cfg: info.config || ({})
  readonly property string scene: info.scene || "snow"
  // The scene's QML file, from the launcher's table.
  readonly property string sceneFileName: {
    var list = info.scenes || []
    for (var i = 0; i < list.length; i++) if (list[i].id === scene) return list[i].file
    return scene === "wet" ? "Wet.qml" : "Snow.qml"
  }
  // What is set on the vivarium's own page.
  function opt(key, usual) { var v = (cfg.set || {})[key]; return v === undefined ? usual : v }
  // what the vivarium says about itself
  readonly property var about: {
    var list = info.scenes || []
    for (var i = 0; i < list.length; i++) if (list[i].id === scene) return list[i]
    return ({})
  }
  readonly property bool play: info.play === true
  // a video plays in a window the scene leaves clear: Burrow's worms hold their fire
  readonly property bool video: info.video === true
  readonly property real speed: Math.max(0.25, Math.min(16, Number(cfg.speed) || 1))

  readonly property real t0: Date.now()
  property real now: Date.now()
  // Scene seconds since the start.
  readonly property real elapsed: (now - t0) / 1000 * warp
  // The weather only changes what it lands on, so some writing always slips by it
  // (faint text, the top bar, anything new on the live screen). Over the second
  // half of the fill time this closes over the whole screen; at 1 nothing of the
  // desktop can be read. Every scene has to honour it, except Burrow: its worms
  // clear the desktop in their own time, and it only uses this if its core fails.
  readonly property real veil: Math.max(0, Math.min(1, (elapsed * speed - 600) / 600))
  readonly property bool interactive: scene !== "wallpaper" && (about.uses === undefined || about.uses.indexOf("play") >= 0) && (play || elapsed >= (Number(cfg.interactiveMinutes) || 0) * 60)
  property bool lockDue: false
  property bool leaving: false
  property bool blackout: false
  property real fade: 1

  FileView {
    id: sceneFile
    path: root.dir + "/scene.json"
    blockLoading: true
  }

  // The idle service drops this file when its lock deadline passes.
  FileView {
    id: lockProbe
    path: root.dir + "/lock-due"
    printErrors: false
    onLoaded: {
      root.lockDue = true
      if (root.cfg.lockWaits === false) root.leave()
    }
  }

  Timer {
    interval: 500
    running: true
    repeat: true
    onTriggered: {
      root.now = Date.now()
      if (root.lockDue || root.test) return
      lockProbe.reload()
    }
  }

  function leave() {
    if (leaving) return
    leaving = true
    // the deadline may have passed since the last look
    if (!lockDue && !test) { lockProbe.reload(); lockProbe.waitForJob() }
    if (lockDue && !test) {
      // Stay opaque until the lock screen is up, so the desktop never shows.
      blackout = true
      lockProc.running = true
      quitTimer.interval = 1800
    } else {
      fadeOut.start()
      quitTimer.interval = 420
    }
    quitTimer.start()
  }

  NumberAnimation { id: fadeOut; target: root; property: "fade"; to: 0; duration: 380; easing.type: Easing.InQuad }
  Timer { id: quitTimer; onTriggered: Qt.quit() }
  Process { id: lockProc; command: ["omarchy-system-lock"] }

  // Locked some other way (lid, Super+Escape): nothing should sit under the lock.
  Process {
    id: lockedProbe
    command: ["omarchy-hyprland-session-locked"]
    onExited: function(code) { if (code === 0 && !root.leaving && !root.test) Qt.quit() }
  }
  Timer { interval: 5000; running: !root.test; repeat: true; onTriggered: if (!lockedProbe.running) lockedProbe.running = true }

  Variants {
    model: Quickshell.screens.filter(function(s) { return !root.only || s.name === root.only })

    PanelWindow {
      id: win
      required property var modelData
      readonly property var sinfo: (root.info.screens || {})[modelData.name] || null
      readonly property real shownAt: Date.now()
      readonly property var holes: sinfo && sinfo.holes ? sinfo.holes : []

      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "scenesaver"
      WlrLayershell.keyboardFocus: root.test ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
      mask: root.test ? noInput : null

      Region { id: noInput }

      Item {
        id: stage
        anchors.fill: parent
        opacity: root.fade
        focus: true

        Keys.onPressed: function(event) {
          event.accepted = true
          if (!root.interactive || event.key === Qt.Key_Escape || (event.key === Qt.Key_Q && !(sceneLoader.item && sceneLoader.item.usesQ))) root.leave()
          else {
            pill.nudge()
            // scenes with keyboard players take the rest (WASD + Space, arrows + Enter)
            if (!event.isAutoRepeat && sceneLoader.item && sceneLoader.item.key) sceneLoader.item.key(event.key, true)
          }
        }
        Keys.onReleased: function(event) {
          event.accepted = true
          if (root.interactive && !event.isAutoRepeat && sceneLoader.item && sceneLoader.item.key) sceneLoader.item.key(event.key, false)
        }

        // A screen the launcher never captured (plugged in since) has no scene.
        Rectangle { anchors.fill: parent; visible: win.sinfo === null || sceneLoader.status === Loader.Error; color: "black"; opacity: root.veil }

        Loader {
          id: sceneLoader
          anchors.fill: parent
          active: win.sinfo !== null && win.width > 0 && win.height > 0
          // A scene that will not load, or says it has failed, gives way to snow.
          property bool broken: false
          readonly property bool gaveUp: status === Loader.Error || (item !== null && item.failed === true)
          onGaveUpChanged: if (gaveUp) Qt.callLater(swap)
          function swap() {
            if (broken || root.sceneFileName === "Snow.qml") return
            console.warn(root.sceneFileName + " failed on " + win.modelData.name + ", showing snow")
            broken = true
          }
          source: broken ? "Snow.qml" : root.sceneFileName
          // video windows show through: the scene is cut away over them
          layer.enabled: win.holes.length > 0
          layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: holeMask
            maskInverted: true
          }
          onLoaded: {
            item.app = root
            item.info = win.sinfo
            item.begin()
          }
        }

        Item {
          id: holeMask
          anchors.fill: parent
          visible: false
          layer.enabled: win.holes.length > 0
          Repeater {
            model: win.holes
            Rectangle {
              required property var modelData
              x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[3]
              color: "black"
            }
          }
        }

        MouseArea {
          id: input
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.AllButtons
          property real seenX: -1
          property real seenY: -1

          // A scene with pressButton is told which button (0 left, 1 right); the
          // others take any button as a click.
          function button(down, which, x, y) {
            var it = sceneLoader.item
            if (!it) return
            if (it.pressButton) {
              var n = which === Qt.LeftButton ? 0 : (which === Qt.RightButton ? 1 : -1)
              if (n < 0) return
              if (down) { held |= which; it.pressButton(n, x, y) }
              else if (held & which) { held &= ~which; it.releaseButton(n, x, y) }
            } else if (down) it.press(x, y)
            else it.release(x, y)
          }

          // Let go of whatever is no longer down, in case its release never came.
          property int held: 0
          function check(buttons, x, y) {
            if (held & Qt.LeftButton && !(buttons & Qt.LeftButton)) button(false, Qt.LeftButton, x, y)
            if (held & Qt.RightButton && !(buttons & Qt.RightButton)) button(false, Qt.RightButton, x, y)
          }

          function settled() { return Date.now() - win.shownAt > 1200 }

          function moved(x, y) {
            if (!settled()) return
            if (root.interactive) {
              pill.nudge()
              if (sceneLoader.item) sceneLoader.item.pointerMove(x, y)
              return
            }
            // A surface appearing under a still pointer reports a position;
            // only real travel dismisses.
            if (seenX < 0) { seenX = x; seenY = y; return }
            if (Math.abs(x - seenX) + Math.abs(y - seenY) > 14) root.leave()
          }

          onPositionChanged: function(mouse) { check(mouse.buttons, mouse.x, mouse.y); moved(mouse.x, mouse.y) }
          onPressed: function(mouse) {
            if (!settled()) return
            if (!root.interactive) { root.leave(); return }
            button(true, mouse.button, mouse.x, mouse.y)
          }
          onReleased: function(mouse) {
            if (root.interactive) button(false, mouse.button, mouse.x, mouse.y)
            check(mouse.buttons, mouse.x, mouse.y)
          }
          onCanceled: check(0, mouseX, mouseY)
          onExited: if (sceneLoader.item) sceneLoader.item.pointerGone()
          onWheel: function(wheel) {
            if (!settled()) return
            if (!root.interactive) { root.leave(); return }
            pill.nudge()
            if (sceneLoader.item && sceneLoader.item.wheel) sceneLoader.item.wheel(wheel.angleDelta.y)
          }
        }

        // Self-test (SCENESAVER_TEST=1 SCENESAVER_DEMO=1): a scripted pointer wanders
        // and clicks every two seconds, with no real input.
        Timer {
          interval: 30
          repeat: true
          running: root.test && Quickshell.env("SCENESAVER_DEMO") === "1" && sceneLoader.item !== null
          property int beat: -1
          onTriggered: {
            var it = sceneLoader.item, t = (Date.now() - win.shownAt) / 1000 - 6
            if (t < 0) return
            var x = stage.width * (0.5 + 0.42 * Math.sin(t * 0.45)), y = stage.height * (0.74 + 0.16 * Math.sin(t * 0.8))
            it.pointerMove(x, y)
            if (Math.floor(t / 2) !== beat) {
              beat = Math.floor(t / 2)
              var which = beat % 2 ? Qt.RightButton : Qt.LeftButton
              input.button(true, which, x, y); input.button(false, which, x, y)
            }
            if (it.key) {
              // and holds a key for each keyboard player in turn
              var k = Math.floor(t / 1.5) % 4
              it.key(Qt.Key_W, k === 0); it.key(Qt.Key_D, k === 1); it.key(Qt.Key_S, k === 2); it.key(Qt.Key_A, k === 3)
              it.key(Qt.Key_Left, k === 0); it.key(Qt.Key_Up, k === 1); it.key(Qt.Key_Right, k === 2); it.key(Qt.Key_Down, k === 3)
              if (k === 2 && beat % 2 === 0) { it.key(Qt.Key_Space, true); it.key(Qt.Key_Return, true) }
            }
          }
        }

        // What there is to play with, for a scene that has more to say than a hint.
        Loader {
          anchors.fill: parent
          sourceComponent: sceneLoader.item && sceneLoader.item.panel ? sceneLoader.item.panel : null
        }

        // The way out once moving the mouse no longer dismisses.
        Rectangle {
          id: pill
          property real shown: 0
          function nudge() { shown = 1; pillHide.restart() }

          anchors.horizontalCenter: parent.horizontalCenter
          y: 14
          width: pillText.implicitWidth + 28
          height: pillText.implicitHeight + 14
          radius: height / 2
          color: Qt.rgba(0.04, 0.04, 0.05, 0.78)
          border.color: Qt.rgba(1, 1, 1, 0.18)
          border.width: 1
          opacity: shown
          visible: opacity > 0.01 && root.interactive && !root.test
          Behavior on shown { NumberAnimation { duration: 250 } }
          Timer { id: pillHide; interval: 3500; onTriggered: pill.shown = 0 }

          Text {
            id: pillText
            anchors.centerIn: parent
            textFormat: Text.PlainText      // a vivarium's own words: never markup, which could fetch a picture
            text: (sceneLoader.item && sceneLoader.item.hint ? sceneLoader.item.hint + "      " : "") + "Leave  ·  Esc"
            color: Qt.rgba(1, 1, 1, 0.82)
            font.pixelSize: 13
          }
          MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: root.leave()
          }
        }
      }

      Rectangle {
        anchors.fill: parent
        color: "black"
        visible: root.blackout
      }
    }
  }
}
