import QtQuick

// A strand of weed rooted at 0,0, growing up. Each joint sways a little more.
Item {
  id: plant
  property var scene: null
  property real seg: 16
  property real amp: 8
  property real ph: 0
  property real grow: 0
  property color tint: "#2f8f5a"
  readonly property real t: scene ? scene.clock : 0

  width: 1
  height: 1
  scale: grow
  visible: grow > 0.02
  transformOrigin: Item.Bottom

  component Seg: Rectangle {
    property int i: 0
    width: Math.max(2, 6.5 - i * 0.8)
    height: plant.seg
    radius: width / 2
    antialiasing: true
    color: Qt.darker(plant.tint, 1.5 - i * 0.09)
    x: parent && i > 0 ? (parent.width - width) / 2 : -width / 2
    y: i > 0 ? -height + 3 : -height
    transformOrigin: Item.Bottom
    rotation: Math.sin(plant.t * 1.1 + plant.ph + i * 0.75) * plant.amp
  }

  Seg { i: 0; Seg { i: 1; Seg { i: 2; Seg { i: 3; Seg { i: 4; Seg { i: 5 } } } } } }
}
