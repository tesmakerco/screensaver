import QtQuick

// Stand-in for Quickshell's IdleMonitor, which needs a compositor: idle after `timeout`
// seconds without Seat.input(), and, unless it ignores holds, never while Seat.held.
Item {
  id: root
  property real timeout: 0
  property bool respectInhibitors: true
  property bool isIdle: false
  readonly property bool counting: enabled && !(respectInhibitors && Seat.held)
  onCountingChanged: { isIdle = false; if (counting) wait.restart(); else wait.stop() }
  Component.onCompleted: if (counting) wait.restart()
  Timer { id: wait; interval: root.timeout * 1000; onTriggered: root.isIdle = true }
  Connections {
    target: Seat
    function onInput() { if (root.counting) { root.isIdle = false; wait.restart() } }
  }
}
