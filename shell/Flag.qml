import QtQuick

// What a full-grown snowman leaves behind, drawn from the foot of its pole.
Item {
  id: flag
  property color tone: "#c2453b"
  property real wave: 0
  property bool best: false      // the highest one on the screen: a gold star on top
  property real up: 0
  width: 1
  height: 1
  property real room: 1          // shorter where the top of the screen is near
  transform: Scale { yScale: flag.up * flag.room; xScale: 0.6 + 0.4 * flag.up }
  NumberAnimation on up { from: 0; to: 1; duration: 700; easing.type: Easing.OutBack }
  Rectangle { x: -9; y: -5; width: 18; height: 8; radius: 4; color: "#dbe5f1" }
  Rectangle { x: -1.5; y: -62; width: 3; height: 62; radius: 1.5; color: "#6b5138"; antialiasing: true }
  Repeater {
    model: 6
    Rectangle {
      required property int index
      x: 1 + index * 5
      y: -60 + Math.sin(flag.wave - index * 0.8) * index * 0.55 + index * 0.7
      width: 5.6
      height: 21 - index * 1.4
      color: index % 2 ? flag.tone : Qt.darker(flag.tone, 1.1)
      antialiasing: true
    }
  }
  Rectangle { visible: !flag.best; x: -3; y: -66; width: 6; height: 6; radius: 3; color: "#cfd6de" }
  Rectangle { visible: flag.best; x: -5; y: -71; width: 10; height: 10; color: "#ffd24a"; antialiasing: true }
  Rectangle { visible: flag.best; x: -5; y: -71; width: 10; height: 10; rotation: 45; color: "#ffd24a"; antialiasing: true }
}
