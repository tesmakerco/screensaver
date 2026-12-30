import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
  // The real scene's rule for lockWaits (shell/shell.qml): off, it leaves at the lock time.
  // $T/stubborn plays a scene that does not.
  property var cfg: JSON.parse(f.text() || "{}").config || ({})
  FileView { id: f; path: Quickshell.env("SCENESAVER_DIR") + "/scene.json"; blockLoading: true }
  Process { running: cfg.lockWaits === false; command: ["sh","-c","[ -e $T/stubborn ] && exit; while [ ! -e $SCENESAVER_DIR/lock-due ]; do sleep .2; done; touch $T/leave"] }
  Process { id: l; running: true; command: ["sh","-c","while [ ! -e $T/leave ]; do sleep .1; done; [ -e $SCENESAVER_DIR/lock-due ] && omarchy-system-lock; [ -e $T/quick ] && { rm $T/locked; date -u +%Y-%m-%dT%H:%M:%S.000Z > $T/unlockedat; }; sleep 1.8"]; onExited: Qt.quit() }
  Process { running: true; command: ["sh","-c","while [ ! -e $T/locked ]; do sleep 1; done; sleep 2"]; onExited: Qt.quit() }
}
