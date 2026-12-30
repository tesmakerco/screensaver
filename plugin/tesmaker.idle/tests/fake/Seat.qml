pragma Singleton
import QtQuick
import Quickshell

// The input and the "stay awake" hold that FakeIdle goes by.
Singleton {
  property bool held: false
  signal input()
}
