import QtQuick

// The desktop's own wallpaper, nothing on top. Any movement ends it.
Item {
  id: root
  property var app: null
  property var info: null
  readonly property string path: app && app.info && app.info.wallpaper ? app.info.wallpaper : ""

  function begin() { picture.source = path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""; cover.opacity = 1 }
  function pointerMove(x, y) {}
  function pointerGone() {}
  function press(x, y) {}
  function release(x, y) {}

  Rectangle {
    id: cover
    anchors.fill: parent
    color: "black"
    opacity: 0
    Behavior on opacity { NumberAnimation { duration: 2500; easing.type: Easing.InOutQuad } }
    Image {
      id: picture
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      sourceSize: Qt.size(root.width * Screen.devicePixelRatio, 0)
    }
  }
}
