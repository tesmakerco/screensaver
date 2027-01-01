import QtQuick
import Burrow

// Burrow, worms under the desktop.
//   All of the world (what is solid, the worms, their ropes and grenades, how it
//   heals) lives in Rust, in burrow/core. This file starts it, passes time and
//   input on, and draws three things on top of each other:
//     the ground     shaders/dirt.frag, from a map with one texel per 2 px cell
//     behind it      worms, seen only through what has been dug
//     in front       eyes, ropes, grenades, crumbs
//   Where nothing has happened nothing is drawn: the live screen shows.
//   One player: keys move the worm, the pointer aims (burrow/core/src/play.rs).
Item {
  id: scene

  property var app: null
  // shell.qml puts this above the scene
  readonly property Component panel: Component { BurrowPanel { world: scene } }
  property bool playing: false             // somebody has touched something in the last 3 s
  property int gun: 1
  property var loads: [1, 1, 1]            // how full each gun is; below 0 it is loading
  property real wormX: -1e4
  property real wormY: -1e4
  property bool byArrows: false            // playing without a mouse
  property var info: null
  property bool ready: false
  property bool waiting: false
  property bool broken: false              // begin() could not make a world
  readonly property bool failed: broken || ground.failed
  property real clock: 0                   // app.elapsed, without its half-second steps
  property real logAt: 0

  onWidthChanged: if (waiting) begin()
  onHeightChanged: if (waiting) begin()
  onFailedChanged: if (failed) console.warn("burrow: the world stopped, snow takes over instead")

  // What is set on this vivarium's own page in the applet (vivariums/*/vivarium.json).
  function opt(key, usual) { return app && app.opt ? app.opt(key, usual) : usual }
  readonly property var gunsOn: [0, 1, 2].filter(function(k) { return opt("guns", ["chain", "m79", "dirt"]).indexOf(["chain", "m79", "dirt"][k]) >= 0 })

  function begin() {
    if (ready || broken) return
    waiting = !(width >= 16 && height >= 16)
    if (waiting) return
    stage.width = width
    stage.height = height
    if (!ground.hasShaders(Qt.resolvedUrl("shaders/")) || !ground.begin(info || {}, width, height, app.speed)) { broken = true; return }
    if (ground.tune) {
      ground.tune(0, { few: 2, swarm: 12 }[opt("worms", "fit")] ?? 0)
      ground.tune(1, { none: 0, plenty: 2 }[opt("blood", "subtle")] ?? 1)
      ground.tune(2, opt("eyes", true) ? 1 : 0)
      ground.tune(3, gunsOn.reduce(function(m, k) { return m + Math.pow(2, k) }, 0))
      ground.tune(4, opt("fights", true) ? 1 : 0)
    }
    clock = app.elapsed
    ready = true
  }

  // button: 0 left, 1 right
  function pressButton(button, x, y) { if (ready) ground.button(button, true, x / fit.xScale, y / fit.yScale) }
  function releaseButton(button, x, y) { if (ready) ground.button(button, false, x / fit.xScale, y / fit.yScale) }
  function press(x, y) { pressButton(0, x, y) }
  function release(x, y) { releaseButton(0, x, y) }
  function pointerMove(x, y) { if (ready) ground.pointer(x / fit.xScale, y / fit.yScale) }
  function pointerGone() { if (ready) ground.pointerGone() }

  // actions, as play.rs has them: 0 left, 1 right, 2 up, 3 down, 4 jump, 5 to 7 one of
  // the guns, 8 next, 9 the one before, 10 dig, 11 load, 12 rope, 13 shoot, and for
  // the arrow keys 14 15 tilt the aim, 16 17 walk
  readonly property var keys: {
    var k = {}
    k[Qt.Key_A] = 0; k[Qt.Key_D] = 1; k[Qt.Key_W] = 2; k[Qt.Key_S] = 3; k[Qt.Key_Space] = 4; k[Qt.Key_Z] = 4
    for (var n = 0; n < 3; n++) k[Qt.Key_1 + n] = 5 + n
    k[Qt.Key_Q] = 8; k[Qt.Key_E] = 10; k[Qt.Key_R] = 11; k[Qt.Key_Shift] = 12; k[Qt.Key_C] = 12; k[Qt.Key_X] = 13
    k[Qt.Key_Up] = 14; k[Qt.Key_Down] = 15; k[Qt.Key_Left] = 16; k[Qt.Key_Right] = 17
    return k
  }
  readonly property bool usesQ: true       // Q is a game key here; Esc leaves
  property real turned: 0
  function look() {
    var p = ground.panel()
    playing = p[0] > 0
    if (!playing) return
    gun = p[1]
    if (p[2] !== loads[0] || p[3] !== loads[1] || p[4] !== loads[2]) loads = [p[2], p[3], p[4]]
    wormX = p[5] * fit.xScale; wormY = p[6] * fit.yScale
    byArrows = p[7] > 0
  }
  function key(code, down) { if (ready && keys[code] !== undefined) ground.key(keys[code], down) }
  // a notch of the wheel, or as much on a touchpad
  function wheel(by) {
    if (!ready) return
    if (turned * by < 0) turned = 0
    turned += by
    if (Math.abs(turned) < 120) return
    ground.key(turned > 0 ? 9 : 8, true)
    turned = 0
  }

  function step(dt) {
    // app.elapsed moves twice a second: run along with it, and jump if it is far off
    clock += dt * (app.warp || 1)
    if (Math.abs(clock - app.elapsed) > 1.5 * (app.warp || 1)) clock = app.elapsed
    ground.step(dt, clock, app.veil, app.interactive === true, app.play === true, app.video === true)
    if (app.interactive || app.play || playing) look()
    if (app.test) {
      logAt += dt
      if (logAt >= 5) { logAt = 0; console.log("burrow " + ground.stats()) }
    }
  }

  function where() { return ground.stats() }

  FrameAnimation {
    running: scene.ready && !(scene.app && scene.app.paused)   // paused: a bench is doing the steps
    onTriggered: scene.step(Math.min(0.05, frameTime))
  }

  // Without a capture there is nothing to make earth of, and without a world
  // nothing to draw it: plain dark closes in instead.
  Rectangle { anchors.fill: parent; visible: scene.broken || (scene.ready && !ground.captured); color: "#0a0d12"; opacity: scene.app ? scene.app.veil : 0 }

  // The world keeps the size it began with; should the screen change, it stretches.
  Item {
    id: stage
    transform: Scale { id: fit; xScale: stage.width > 0 ? scene.width / stage.width : 1; yScale: stage.height > 0 ? scene.height / stage.height : 1 }

    BurrowDirt { id: ground; width: cw; height: ch }
    ShaderEffectSource {
      id: cellMap
      width: ground.cw; height: ground.ch
      opacity: 0   // only read by the two below
      sourceItem: scene.ready ? ground : null
      hideSource: true
      smooth: true
      textureSize: Qt.size(ground.cw, ground.ch)   // one texel a cell, whatever the display's scale
    }

    BurrowEarth { anchors.fill: parent; dirt: ground; cells: cellMap; shaders: Qt.resolvedUrl("shaders/") }
    BurrowSprites { anchors.fill: parent; dirt: ground; front: false; cells: cellMap; shaders: Qt.resolvedUrl("shaders/") }
    BurrowSprites { anchors.fill: parent; dirt: ground; front: true }
  }
}
