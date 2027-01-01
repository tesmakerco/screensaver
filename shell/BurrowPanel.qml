import QtQuick

// What there is to play Burrow with, in one thin strip on the bottom edge of the screen:
// the three guns, the one in hand with its name, and the keys. It comes up with the first
// input and fades when there has been none for 3 s (QUIET in burrow/core/src/play.rs).
// The keys go after a while of playing, the guns stay. shell.qml puts it above the scene,
// so that a video window cuts nothing out of it.
Item {
  id: panel
  property var world: null
  readonly property bool arrows: world ? world.byArrows : false
  readonly property bool playing: world !== null && world.playing
  property bool keys: true
  // the worm must not get lost behind it
  readonly property bool inTheWay: world !== null && world.wormY > height - box.height - 26 && Math.abs(world.wormX - width / 2) < box.width / 2 + 20

  readonly property var guns: [
    { name: "Chaingun", tint: "#b9c4cf" },
    { name: "M79", tint: "#8fbf80" },
    { name: "Dirt gun", tint: "#c99a5e" }
  ]
  readonly property var help: arrows
    ? [["\u2190 \u2192", "move"], ["\u2191 \u2193", "aim"], ["Z", "jump"], ["X", "shoot"], ["C", "rope"], ["E", "dig"], ["Q", "swap"]]
    : [["A D", "move"], ["W", "jump"], ["click", "shoot"], ["right click", "rope"], ["E", "dig"], ["wheel", "swap"]]

  onPlayingChanged: if (playing) { keys = true; learnt.restart() }
  onArrowsChanged: { keys = true; learnt.restart() }
  Timer { id: learnt; interval: 15000; onTriggered: panel.keys = false }

  Rectangle {
    id: box
    property real shown: panel.playing ? 1 : 0
    property real thin: panel.inTheWay ? 0.3 : 1
    Behavior on shown { NumberAnimation { duration: box.shown > 0.5 ? 1200 : 250; easing.type: Easing.InOutQuad } }
    Behavior on thin { NumberAnimation { duration: 250 } }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    transformOrigin: Item.Bottom
    scale: Math.min(1, panel.width / Math.max(1, width))
    width: row.width + 24
    height: 24
    topLeftRadius: 8; topRightRadius: 8
    color: Qt.rgba(0.04, 0.04, 0.05, 0.6)
    opacity: shown * thin
    visible: opacity > 0.01

    Row {
      id: row
      anchors.centerIn: parent
      height: parent.height
      spacing: 14

      Repeater {
        model: panel.guns
        Gun {
          required property var modelData
          required property int index
          visible: panel.world === null || panel.world.gunsOn.indexOf(index) >= 0
          shape: index
          name: modelData.name
          tint: modelData.tint
          on: panel.world !== null && panel.world.gun === index
          load: panel.world ? panel.world.loads[index] : 1
        }
      }

      Item {
        height: parent.height
        width: panel.keys ? words.width : 0
        visible: width > 0.5
        clip: true
        opacity: panel.keys ? 1 : 0
        Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
        Behavior on opacity { NumberAnimation { duration: 500 } }
        Row {
          id: words
          height: parent.height
          spacing: 12
          Rectangle { width: 1; height: 12; color: Qt.rgba(1, 1, 1, 0.18); anchors.verticalCenter: parent.verticalCenter }
          Repeater {
            model: panel.help
            Row {
              required property var modelData
              anchors.verticalCenter: parent.verticalCenter
              spacing: 4
              Text { text: modelData[0]; color: Qt.rgba(1, 1, 1, 0.82); font.pixelSize: 12; font.bold: true }
              Text { text: modelData[1]; color: Qt.rgba(1, 1, 1, 0.5); font.pixelSize: 12 }
            }
          }
        }
      }
    }
  }

  // a number, the gun as it looks in the worm's hands, its name while it is in hand, and
  // a line under it for what is loaded
  component Gun: Item {
    id: gun
    property int shape
    property string name
    property color tint
    property bool on: false
    property real load: 1        // below 0 it is loading
    readonly property bool busy: load < 0
    width: face.width; height: parent.height
    opacity: on ? 1 : 0.5

    Row {
      id: face
      height: parent.height
      spacing: 5
      Text { text: gun.shape + 1; color: Qt.rgba(1, 1, 1, 0.75); font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
      Item {
        width: 24; height: 12
        anchors.verticalCenter: parent.verticalCenter
        // chaingun: long and thin
        Item {
          visible: gun.shape === 0; anchors.fill: parent
          Rectangle { x: 0; y: 3; width: 9; height: 6; radius: 1.5; color: Qt.darker(gun.tint, 1.5) }
          Rectangle { x: 8; y: 3.5; width: 16; height: 1.6; color: gun.tint }
          Rectangle { x: 8; y: 6.5; width: 16; height: 1.6; color: gun.tint }
        }
        // M79: short and fat, with its round
        Item {
          visible: gun.shape === 1; anchors.fill: parent
          Rectangle { x: 0; y: 5; width: 6; height: 4; radius: 1; color: "#7a5a3c" }
          Rectangle { x: 5; y: 2.5; width: 10; height: 7; radius: 1.5; color: gun.tint }
          Rectangle { x: 18; y: 3; width: 6; height: 6; radius: 3; color: "#e8935a" }
        }
        // dirt gun: a wide mouth and a clod
        Item {
          visible: gun.shape === 2; anchors.fill: parent
          Rectangle { x: 0; y: 4; width: 9; height: 4; radius: 1; color: Qt.darker(gun.tint, 1.4) }
          Rectangle { x: 8; y: 1.5; width: 5; height: 9; radius: 1; color: gun.tint }
          Rectangle { x: 16; y: 2; width: 8; height: 7; radius: 3; rotation: 20; color: "#8a6a48" }
        }
      }
      Text {
        visible: gun.on
        text: gun.name; color: Qt.rgba(1, 1, 1, 0.88); font.pixelSize: 12
        anchors.verticalCenter: parent.verticalCenter
      }
    }
    Rectangle {
      visible: gun.on || gun.busy
      anchors.bottom: parent.bottom; anchors.bottomMargin: 1
      width: parent.width * Math.max(0, Math.min(1, gun.busy ? 1 + gun.load : gun.load)); height: 2; radius: 1
      color: gun.busy ? "#ffb938" : gun.tint
      opacity: 0.8
    }
  }
}
