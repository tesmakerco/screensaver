import QtQuick
import "../IdleModel.js" as Model

// Run: tests/run.sh
QtObject {
  Component.onCompleted: {
    var bad = 0
    function eq(name, got, want) { if (got !== want) { bad++; console.warn("FAIL " + name) } }
    eq("a clean exit is a lock", Model.shouldRetryLock(0, 0, false), false)
    eq("a failure locks again", Model.shouldRetryLock(1, 0, false), true)
    eq("a kill locks again", Model.shouldRetryLock(9, 1, false), true)
    eq("a crash with code 0 locks again", Model.shouldRetryLock(0, 1, false), true)
    eq("only once after a failure", Model.shouldRetryLock(1, 0, true), false)
    eq("only once after a crash", Model.shouldRetryLock(9, 1, true), false)
    eq("the first of three times", Model.firstIdleTimeout(300, 720, 60), 60)
    eq("only the screen off", Model.firstIdleTimeout(0, 0, 600), 600)
    eq("none set", Model.firstIdleTimeout(0, 0, 0), 0)
    console.log(bad ? "model: FAILED" : "model: ok")
    Qt.exit(bad ? 1 : 0)
  }
}
