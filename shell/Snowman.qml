import QtQuick

// A snowman drawn from its base point (bottom centre at 0,0).
Item {
  id: man
  property real r1: 24
  property real r2: 18
  property real r3: 13
  property real look: 0      // -1 left .. 1 right
  property real squash: 1    // 1 = normal, <1 squat, >1 stretched
  property bool wave: false
  property real born: 0
  property bool hero: false   // a player's: it wears a scarf in the player's colour
  property color cap: "#c2453b"

  property bool full: false   // full grown: a gold star until it plants its flag

  readonly property real cy1: -r1 * 0.75
  readonly property real cy2: cy1 - r1 * 0.78 - r2 * 0.7
  readonly property real cy3: cy2 - r2 * 0.78 - r3 * 0.7

  width: 1
  height: 1
  property real tilt: 0      // degrees, leaning over about the base
  transform: [
    Scale { yScale: man.squash * man.born; xScale: (2 - man.squash) * man.born },
    Rotation { angle: man.tilt }
  ]
  NumberAnimation on born { from: 0.3; to: 1; duration: 520; easing.type: Easing.OutBack }

  component Ball: Rectangle {
    property real r: 10
    property real cy: 0
    x: -r
    y: cy - r
    width: r * 2
    height: r * 2
    radius: r
    antialiasing: true
    gradient: Gradient {
      GradientStop { position: 0; color: "#c3cedb" }
      GradientStop { position: 1; color: "#566378" }
    }
  }

  component Arm: Rectangle {
    property real side: 1
    property real rest: 24
    width: man.r2 * 1.35
    height: Math.max(2, man.r2 * 0.13)
    radius: height / 2
    color: "#5b4633"
    antialiasing: true
    x: side > 0 ? man.r2 * 0.7 : -man.r2 * 0.7 - width
    y: man.cy2 - man.r2 * 0.2
    transformOrigin: side > 0 ? Item.Left : Item.Right
    rotation: -side * rest
  }

  Arm { side: -1 }
  Arm {
    id: rightArm
    side: 1
    SequentialAnimation on rest {
      running: man.wave
      loops: Animation.Infinite
      NumberAnimation { to: 62; duration: 240; easing.type: Easing.InOutSine }
      NumberAnimation { to: 28; duration: 240; easing.type: Easing.InOutSine }
    }
  }

  Ball { r: man.r1; cy: man.cy1 }
  Ball { r: man.r2; cy: man.cy2 }
  Ball { r: man.r3; cy: man.cy3 }

  Rectangle {
    visible: man.hero
    width: man.r3 * 1.9
    height: man.r3 * 0.5
    radius: height / 2
    color: man.cap
    antialiasing: true
    x: -width / 2
    y: man.cy3 + man.r3 * 0.62
  }
  Rectangle {
    visible: man.hero
    width: man.r3 * 0.42
    height: man.r3 * 1.1
    radius: width / 2
    color: Qt.darker(man.cap, 1.18)
    antialiasing: true
    x: man.r3 * 0.35
    y: man.cy3 + man.r3 * 0.8
  }

  Repeater {
    model: 2
    Rectangle {
      required property int index
      visible: man.full
      width: 13; height: 13
      x: -6.5; y: man.cy3 - man.r3 - 22
      rotation: index * 45
      color: "#ffd24a"
      antialiasing: true
    }
  }

  Repeater {
    model: 2
    Rectangle {
      required property int index
      width: man.r2 * 0.2
      height: width
      radius: width / 2
      color: "#1c2028"
      x: man.look * man.r2 * 0.2 - width / 2
      y: man.cy2 - man.r2 * 0.35 + index * man.r2 * 0.5
    }
  }

  Repeater {
    model: 2
    Rectangle {
      required property int index
      width: man.r3 * 0.24
      height: width
      radius: width / 2
      color: "#14171d"
      x: (index === 0 ? -1 : 1) * man.r3 * 0.36 + man.look * man.r3 * 0.28 - width / 2
      y: man.cy3 - man.r3 * 0.28
    }
  }

  Rectangle {
    width: man.r3 * 0.62
    height: man.r3 * 0.2
    radius: height / 2
    color: "#ca7d2a"
    antialiasing: true
    x: man.look * man.r3 * 0.3 + (man.look >= 0 ? 0 : -width)
    y: man.cy3 + man.r3 * 0.02
  }
}
