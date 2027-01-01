import QtQuick
import Wallbox

// A vivarium somebody made (~/.local/share/scenesaver/vivariums), on screen. Its
// scene.js runs in a box of its own (../box): this file only passes time, input and
// what it may know of the desktop in, and draws nothing itself.
Item {
  id: scene

  property var app: null
  property var info: null
  property bool ready: false
  readonly property bool failed: box.failed
  readonly property bool usesQ: true       // letters belong to the vivarium; Esc leaves
  readonly property var about: app ? app.about : ({})
  readonly property bool quiet: about.start === "quiet"
  readonly property string hint: {
    var how = about.controls || []
    return app && app.interactive ? how.map(function(c) { return c[0] + " " + c[1] }).join("  ·  ") : ""
  }
  property real clock: 0
  property real touchedAt: -100
  readonly property real takeover: app ? Math.min(1, clock * app.speed / 1200) : 0
  // The desktop goes dark in the second half. The box darkens the pieces of it that it
  // draws by the same sum (Box::take). If the box stops, so does its clock: then the shell's.
  readonly property real dusk: failed ? (app ? app.veil : 0) : Math.max(0, takeover * 2 - 1)
  property bool waiting: false

  readonly property var names: {
    var k = {}
    k[Qt.Key_Left] = "left"; k[Qt.Key_Right] = "right"; k[Qt.Key_Up] = "up"; k[Qt.Key_Down] = "down"; k[Qt.Key_Space] = "space"
    k[Qt.Key_Return] = "enter"; k[Qt.Key_Enter] = "enter"; k[Qt.Key_Shift] = "shift"; k[Qt.Key_Control] = "ctrl"; k[Qt.Key_Tab] = "tab"; k[Qt.Key_Backspace] = "backspace"
    for (var i = 0; i < 26; i++) k[Qt.Key_A + i] = String.fromCharCode(97 + i)
    for (i = 0; i < 10; i++) k[Qt.Key_0 + i] = String(i)
    return k
  }

  onWidthChanged: if (waiting) begin()
  onHeightChanged: if (waiting) begin()

  function begin() {
    if (ready) return
    waiting = !(width >= 16 && height >= 16)
    if (waiting) return
    var sees = about.sees || "nothing", q = info || {}, kx = width / (q.gw || 1), ky = height / (q.gh || 1)
    function boxes(list) { return (list || []).map(function(b) { return { x: b[0], y: b[1], w: b[2], h: b[3] } }) }
    var world = { width: width, height: height, overDesktop: quiet, settings: app.cfg.set || {}, screen: q.screen || { number: 0, count: 1, main: true }, videos: sees === "nothing" ? [] : boxes(q.holes),
      words: sees === "nothing" ? [] : (q.sections || []).slice(0, 6000).map(function(b) { return { x: b[0] * kx, y: b[1] * ky, w: (b[2] - b[0] + 1) * kx, h: (b[3] - b[1] + 1) * ky } }),
      windows: sees === "nothing" ? [] : boxes(q.windows) }
    ready = box.begin(about.folder || "", world, sees === "picture" ? q.shot || "" : "", app.saves ? app.saves + "/" + about.id + "-" + world.screen.number + ".json" : "")
    if (!quiet) cover.opacity = 1
    arrive.opacity = 1
  }

  function touched() { touchedAt = clock }
  function pressButton(button, x, y) { touched(); box.send("press", x, y, button) }
  function releaseButton(button, x, y) { box.send("release", x, y, button) }
  function press(x, y) { pressButton(0, x, y) }
  function release(x, y) { releaseButton(0, x, y) }
  function pointerMove(x, y) { touched(); box.send("move", x, y) }
  function pointerGone() { box.send("gone") }
  function key(code, down) { if (names[code]) { touched(); box.send("key", names[code], down) } }
  property real turned: 0
  function wheel(by) { touched(); turned += by; if (Math.abs(turned) >= 120) { box.send("wheel", turned > 0 ? 1 : -1); turned = 0 } }

  FrameAnimation {
    running: scene.ready && !box.failed
    onTriggered: {
      var dt = Math.min(0.05, frameTime) * (scene.app.warp || 1)
      scene.clock += dt
      box.step(dt, scene.clock, scene.takeover, scene.app.interactive === true, scene.app.interactive === true && scene.clock - scene.touchedAt < 8)
    }
  }

  // Full cover from the start, or (a quiet start) in time. Pieces of the desktop that it
  // draws on top go dark with it, so nothing on the desktop can be read by the end, same as
  // with snow and rain.
  Rectangle { id: cover; anchors.fill: parent; color: "black"; opacity: 0; visible: !scene.quiet; Behavior on opacity { NumberAnimation { duration: 2500; easing.type: Easing.InOutQuad } } }
  Rectangle { anchors.fill: parent; color: "black"; visible: scene.quiet; opacity: scene.dusk }
  Item {
    id: arrive
    anchors.fill: parent
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: 2500; easing.type: Easing.InOutQuad } }
    WallpaperBox { id: box; anchors.fill: parent }
  }
}
