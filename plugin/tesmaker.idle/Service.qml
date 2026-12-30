import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "IdleModel.js" as IdleModel

Item {
  id: root

  // Injected by omarchy-shell (the first-party service loader).
  property var shell: null

  readonly property string home: Quickshell.env("HOME")
  readonly property string stayAwakeStateDir: home + "/.local/state/omarchy/indicators"
  readonly property string stayAwakeStatePath: stayAwakeStateDir + "/stay-awake"
  readonly property int defaultScreensaverSeconds: 150
  readonly property int defaultLockSeconds: 300
  readonly property var idleConfig: shell && shell.shellConfig && shell.shellConfig.idle
    ? shell.shellConfig.idle : (shell && shell.idleConfig ? shell.idleConfig : ({}))
  readonly property int screensaverTimeoutSeconds: secondsFromConfig(idleConfig.screensaver, defaultScreensaverSeconds)
  readonly property int lockTimeoutSeconds: secondsFromConfig(idleConfig.lock, defaultLockSeconds)
  readonly property bool screensaverEnabled: screensaverTimeoutSeconds > 0
  readonly property bool lockEnabled: lockTimeoutSeconds > 0
  // 0, the default, leaves the screen on. The lock service has its own time for a locked screen.
  readonly property int screenOffTimeoutSeconds: secondsFromConfig(idleConfig.screenOff, 0)
  readonly property bool screenOffEnabled: screenOffTimeoutSeconds > 0
  readonly property bool idleTimersEnabled: screensaverEnabled || lockEnabled || screenOffEnabled
  readonly property int firstIdleTimeoutSeconds: IdleModel.firstIdleTimeout(screensaverTimeoutSeconds, lockTimeoutSeconds, screenOffTimeoutSeconds)
  readonly property int screensaverDelaySeconds: IdleModel.delayAfterFirstIdle(screensaverTimeoutSeconds, firstIdleTimeoutSeconds)
  readonly property int lockDelaySeconds: IdleModel.delayAfterFirstIdle(lockTimeoutSeconds, firstIdleTimeoutSeconds)
  readonly property int screenOffDelaySeconds: IdleModel.delayAfterFirstIdle(screenOffTimeoutSeconds, firstIdleTimeoutSeconds)
  readonly property bool idleEnabled: stayAwakeStateLoaded && !stayAwake
  property int watchingCheckSeconds: 15
  readonly property string screensaverClass: "org.omarchy.screensaver"

  property bool stayAwake: false
  property bool stayAwakeStateLoaded: false
  property bool hasPendingStayAwakePersist: false
  property bool pendingStayAwakePersist: false
  property bool idledThisCycle: false
  property bool lockRetried: false
  property bool screensaverStartedThisCycle: false
  // The screen went off for this idle; false again at the next input.
  property bool screenOff: false
  // Input was reported just after the screens went dark or a lock came up. That can
  // be the compositor and not a person, so the next input decides (see maybeOwnDoing).
  property bool activityInDoubt: false
  // Nobody touched anything for the wait, but a video plays: no idle cycle until it ends.
  property bool watching: false
  // What waits for the answer whether a video plays: "lock", "screenOff".
  property var afterAsking: []
  property string lastEvent: "starting"
  property string lastEventAt: ""
  property var screensaverWindows: ({})
  property int screensaverWindowCount: 0

  function secondsFromConfig(value, fallback) {
    return IdleModel.secondsFromConfig(value, fallback)
  }

  function nowIso() {
    return new Date().toISOString()
  }

  function logEvent(event, details) {
    var suffix = details === undefined || details === null || details === "" ? "" : ": " + String(details)
    root.lastEventAt = nowIso()
    root.lastEvent = event + suffix
    console.log("omarchy idle " + root.lastEventAt + " " + root.lastEvent)
  }

  function runProcess(process, label, command) {
    if (process.running) {
      logEvent("process-skip", label + " already running")
      return false
    }
    logEvent("process-start", label + " " + command)
    process.command = ["bash", "-lc", command]
    process.running = true
    return true
  }

  function launchScreensaver() {
    root.screensaverStartedThisCycle = true
    screensaverLaunchGraceTimer.restart()
    // The idle scene (scenesaver) takes the idle when one is picked for the power
    // it is on; otherwise the stock screensaver runs.
    runProcess(screensaverProcess, "screensaver", "[[ $(omarchy-shell lock isLocked 2>/dev/null) == \"true\" ]] || \"$HOME/.local/bin/scenesaver\" idle-start || omarchy-launch-screensaver")
  }

  function lockSystem(reason) {
    logEvent("lock-system", reason || "requested")
    screensaverTimer.stop()
    lockTimer.stop()
    screensaverLaunchGraceTimer.stop()
    root.idledThisCycle = false
    root.screensaverStartedThisCycle = false
    resetScreensaverWindows()
    // While the idle scene is up it owns the lock: it locks when someone leaves
    // it, or by now if lockWaits is off. If it is not running, lock now.
    // This may run for as long as the scene is up (scenesaver, in the screensaver
    // repo, decides that), so a later deadline then only logs process-skip. If it
    // fails or is killed, lockProcess below runs the normal lock once.
    root.lockRetried = false
    ownDoingTimer.restart()
    runProcess(lockProcess, "lock", "\"$HOME/.local/bin/scenesaver\" lock-due || omarchy-system-lock")
  }

  // The screen-off time runs on past a lock, so it is not part of the cycle's end
  // in lockSystem(). Only input (or stay-awake) stops it.
  function turnScreenOff() {
    if (!root.idleEnabled || !root.screenOffEnabled || root.screenOff) return
    root.screenOff = true
    ownDoingTimer.restart()
    runProcess(screenOffProcess, "screen-off", "exec \"$HOME/.local/bin/scenesaver\" screen-off")
  }

  // Going dark and locking can make the compositor report activity, like starting the
  // screensaver can. For a moment after either, activity must not cancel the lock or
  // the screen-off that is still to come. A person who really is back keeps moving, or
  // moves again: doubtMonitor sees both.
  function maybeOwnDoing() {
    if (!ownDoingTimer.running || !(root.screenOff || screenOffTimer.running || root.afterAsking.length > 0)) return false
    logEvent("activity-in-doubt")
    root.activityInDoubt = true
    doubtSettleTimer.restart()
    return true
  }

  function endScreenOff() {
    root.activityInDoubt = false
    root.afterAsking = []
    doubtSettleTimer.stop()
    screenOffTimer.stop()
    darkAgainTimer.stop()
    if (!root.screenOff) return
    root.screenOff = false
    screenOffProcess.running = false
    runProcess(wakeProcess, "wake", "omarchy-system-wake")
  }

  // The first wait has passed. A video that does not hold the screen awake (Plex) looks
  // like an empty room to the monitors, so ask before anything starts.
  function beginAway() {
    if (root.idledThisCycle || !root.idleEnabled || !root.idleTimersEnabled) return
    if (idleMonitor.isIdle) askWatching()
    else if (awayMonitor.isIdle) runProcess(videoSceneProcess, "video-scene", "[[ $(omarchy-shell lock isLocked 2>/dev/null) == \"true\" ]] || exec timeout -k 2 \"${WATCHING_LIMIT:-60}\" \"$HOME/.local/bin/scenesaver\" video-start")
  }

  function askWatching() {
    if (!watchingProcess.running) watchingProcess.running = true
  }

  // A lock or screen-off time has come. A video may have begun since the idle did (from
  // a phone or a remote), so ask first. Only a clear yes holds them back.
  function unlessWatching(what) {
    if (root.afterAsking.indexOf(what) < 0) root.afterAsking = root.afterAsking.concat([what])
    askWatching()
  }

  function answered(playing) {
    var due = root.afterAsking
    root.afterAsking = []
    if (due.length === 0) return false
    if (playing) {
      // Everything waits for its end, and then the whole idle counts again.
      screensaverTimer.stop()
      lockTimer.stop()
      screenOffTimer.stop()
      root.idledThisCycle = false
      root.screensaverStartedThisCycle = false
      holdForVideo()
      return true
    }
    if (due.indexOf("screenOff") >= 0) turnScreenOff()
    if (due.indexOf("lock") >= 0 && root.idledThisCycle && root.lockEnabled) lockSystem("lock-timeout")
    return true
  }

  function stillAway() { return idleMonitor.isIdle || awayMonitor.isIdle }

  function holdForVideo() {
    if (!root.watching) logEvent("watching")
    root.watching = true
    afterVideoTimer.stop()
    watchingTimer.restart()
  }

  function endWatching() {
    root.watching = false
    watchingTimer.stop()
    afterVideoTimer.stop()
  }

  function startIdleCycle() {
    endWatching()
    if (root.idledThisCycle) {
      logEvent("idle-cycle-already-running")
      return
    }

    logEvent("idle-cycle-start", "screensaver=" + root.screensaverTimeoutSeconds + " lock=" + root.lockTimeoutSeconds)
    root.idledThisCycle = true
    root.screensaverStartedThisCycle = false
    resetScreensaverWindows()

    // Set this cycle's deadlines once: a bound interval would restart a pending
    // timer from the moment shell.json changes, locking early or late.
    if (root.screensaverEnabled) {
      if (root.screensaverDelaySeconds === 0) launchScreensaver()
      else {
        screensaverTimer.interval = root.screensaverDelaySeconds * 1000
        screensaverTimer.restart()
      }
    }

    if (root.lockEnabled) {
      if (root.lockDelaySeconds === 0) lockSystem("lock-timeout-immediate")
      else {
        lockTimer.interval = root.lockDelaySeconds * 1000
        lockTimer.restart()
      }
    }

    if (root.screenOffEnabled && !root.screenOff && !screenOffTimer.running) {
      screenOffTimer.interval = Math.max(1, root.screenOffDelaySeconds * 1000)
      screenOffTimer.restart()
    }
  }

  function cancelIdleCycle(reason) {
    logEvent("idle-cycle-cancel", reason || "requested")
    endWatching()
    screensaverTimer.stop()
    lockTimer.stop()
    screensaverLaunchGraceTimer.stop()

    endScreenOff()
    if (root.idledThisCycle && !wakeProcess.running) runProcess(wakeProcess, "wake", "omarchy-system-wake")

    root.idledThisCycle = false
    root.screensaverStartedThisCycle = false
    resetScreensaverWindows()
  }

  function resetScreensaverWindows() {
    root.screensaverWindows = ({})
    root.screensaverWindowCount = 0
  }

  function setScreensaverWindow(address, visible) {
    var next = IdleModel.screensaverWindowsAfter(root.screensaverWindows, address, visible)
    root.screensaverWindows = next.windows
    root.screensaverWindowCount = next.count
  }

  function handleScreensaverWindowOpened(address) {
    setScreensaverWindow(address, true)
    screensaverLaunchGraceTimer.stop()
  }

  function handleScreensaverWindowClosed(address) {
    setScreensaverWindow(address, false)

    if (!root.idleEnabled || !root.idledThisCycle || !root.screensaverStartedThisCycle) return
    if (root.screensaverWindowCount > 0) return

    // The user dismissed the screensaver before the lock deadline. Treat that
    // as activity and cancel the pending lock; the lock timer is only allowed
    // to fire while the screensaver remains up.
    root.cancelIdleCycle("screensaver-dismissed")
  }

  function eventParts(event, count) {
    return IdleModel.eventParts(event, count)
  }

  function handleHyprlandEvent(event) {
    var name = String(event && event.name ? event.name : "")
    if (name === "openwindow") {
      var open = eventParts(event, 4)
      if (String(open[2] || "") === root.screensaverClass) root.handleScreensaverWindowOpened(open[0])
    } else if (name === "closewindow") {
      var close = eventParts(event, 1)
      var address = String(close[0] || "")
      if (root.screensaverWindows[address]) root.handleScreensaverWindowClosed(address)
    }
  }

  function handleActiveSignal() {
    if (maybeOwnDoing()) return
    endWatching()
    if (!root.idledThisCycle) {
      endScreenOff()
      return
    }

    // Starting the screensaver can make the compositor report activity. Keep
    // the lock timer running once the screensaver exists (or during its short
    // launch grace); Hyprland window events cancel the cycle if it exits before
    // the normal lock deadline.
    if (!root.screenOff && root.screensaverStartedThisCycle && (root.screensaverWindowCount > 0 || screensaverLaunchGraceTimer.running)) {
      logEvent("idle-monitor-active", "screensaver cycle remains armed")
      return
    }

    cancelIdleCycle("activity")
  }

  function handleIdleChanged() {
    logEvent("idle-monitor", idleMonitor.isIdle ? "idle" : "active")
    if (!root.idleEnabled || !root.idleTimersEnabled) return

    if (idleMonitor.isIdle) beginAway()
    // An app took a hold on the idle timer, but nobody has touched anything.
    else if (awayMonitor.isIdle) logEvent("idle-hold", "still away")
    else handleActiveSignal()
  }

  function statusJson() {
    return JSON.stringify({
      enabled: root.idleEnabled,
      stayAwake: root.stayAwake,
      stayAwakeStateLoaded: root.stayAwakeStateLoaded,
      stayAwakeStatePath: root.stayAwakeStatePath,
      idle: idleMonitor.isIdle,
      inIdleCycle: root.idledThisCycle,
      screensaverStarted: root.screensaverStartedThisCycle,
      screensaver: root.screensaverTimeoutSeconds,
      lock: root.lockTimeoutSeconds,
      screensaverDelay: root.screensaverDelaySeconds,
      lockDelay: root.lockDelaySeconds,
      screenOff: root.screenOffTimeoutSeconds,
      screenIsOff: root.screenOff,
      watching: root.watching,
      screensaverWindows: root.screensaverWindowCount,
      timers: {
        screensaver: screensaverTimer.running,
        lock: lockTimer.running,
        screenOff: screenOffTimer.running,
        screensaverLaunchGrace: screensaverLaunchGraceTimer.running
      },
      processes: {
        screensaver: screensaverProcess.running,
        lock: lockProcess.running,
        wake: wakeProcess.running
      },
      lastEvent: root.lastEvent,
      lastEventAt: root.lastEventAt
    })
  }

  function persistStayAwake(value) {
    var command = value
      ? "mkdir -p \"$HOME/.local/state/omarchy/indicators\" && touch \"$HOME/.local/state/omarchy/indicators/stay-awake\""
      : "rm -f \"$HOME/.local/state/omarchy/indicators/stay-awake\""

    if (stayAwakeStateWriter.running) {
      root.pendingStayAwakePersist = !!value
      root.hasPendingStayAwakePersist = true
      return
    }

    stayAwakeStateWriter.command = ["bash", "-lc", command]
    stayAwakeStateWriter.running = true
  }

  function refreshStayAwakeState() {
    if (!stayAwakeStateProbe.running) stayAwakeStateProbe.running = true
  }

  function applyStayAwake(value, persist, reason) {
    var enabled = !!value
    var changed = !root.stayAwakeStateLoaded || root.stayAwake !== enabled

    if (persist) persistStayAwake(enabled)

    root.stayAwake = enabled
    root.stayAwakeStateLoaded = true

    if (!changed) return enabled ? "disabled" : "enabled"

    logEvent("stay-awake", (enabled ? "enabled" : "disabled") + (reason ? " " + reason : ""))
    if (enabled) cancelIdleCycle("stay-awake")
    else Qt.callLater(root.handleIdleChanged)

    return enabled ? "disabled" : "enabled"
  }

  function setIdleEnabled(value) {
    return applyStayAwake(!value, true, "ipc")
  }

  // With both timeouts at 0 the monitor stops reporting, so nothing else would end a running cycle.
  onIdleTimersEnabledChanged: if (!idleTimersEnabled) cancelIdleCycle("idle-timers-disabled")

  // Quickshell 0.3.2 frees the idle notification and allocates the replacement
  // at the same address when only the timeout changes. The binding then keeps
  // the dead object, so the screensaver never starts again. Drop the monitor
  // after each timeout change and let the next one subscribe.
  property bool idleMonitorRearming: false

  Timer {
    id: idleRearmTimer
    interval: 150
    repeat: false
    onTriggered: root.idleMonitorRearming = false
  }

  onFirstIdleTimeoutSecondsChanged: {
    if (!root.stayAwakeStateLoaded) return
    root.logEvent("idle-monitor-rearm", "timeout=" + root.firstIdleTimeoutSeconds)
    root.idleMonitorRearming = true
    idleRearmTimer.restart()
  }

  IdleMonitor {
    id: idleMonitor
    enabled: root.idleEnabled && root.idleTimersEnabled && !root.idleMonitorRearming
    timeout: Math.max(1, root.firstIdleTimeoutSeconds)
    respectInhibitors: true
    onIsIdleChanged: root.handleIdleChanged()
  }

  // Apps can hold the monitor above off. This one only knows whether somebody is
  // there. When it goes idle on its own, scenesaver looks at what holds the other:
  // a video is left alone (or gets the idle scene round it, if that is switched on),
  // and for any other app (exit 3, Claude working) the idle runs as usual.
  IdleMonitor {
    id: awayMonitor
    enabled: idleMonitor.enabled
    timeout: Math.max(1, root.firstIdleTimeoutSeconds)
    respectInhibitors: false
    onIsIdleChanged: {
      if (!isIdle) {
        root.handleActiveSignal()
        return
      }
      root.activityInDoubt = false
      heldTimer.restart()
    }
  }

  // With no hold both monitors go idle at the same moment, in either order; only a
  // first one that stays off means that an app holds it.
  Timer {
    id: heldTimer
    interval: 500
    repeat: false
    onTriggered: {
      if (!awayMonitor.isIdle || idleMonitor.isIdle || root.idledThisCycle) return
      root.beginAway()
    }
  }

  // With a time limit: no answer must not mean no lock.
  Process {
    id: watchingProcess
    command: ["bash", "-lc", "exec timeout -k 2 \"${WATCHING_LIMIT:-20}\" \"$HOME/.local/bin/scenesaver\" watching"]
    onExited: function(exitCode, exitStatus) {
      var playing = exitCode === 0 && exitStatus === 0
      if (root.answered(playing)) return
      if (root.idledThisCycle || !root.idleEnabled || !root.stillAway()) return
      if (playing) root.holdForVideo()
      // The video is over: the times count from here, as when an app lets go of its hold.
      else if (root.watching) {
        root.logEvent("watching-over")
        root.endWatching()
        afterVideoTimer.interval = Math.max(1, root.firstIdleTimeoutSeconds) * 1000
        afterVideoTimer.restart()
      } else if (idleMonitor.isIdle) root.startIdleCycle()
      // An app took a hold on the idle timer while this was being asked.
      else root.beginAway()
    }
  }

  Timer {
    id: watchingTimer
    interval: root.watchingCheckSeconds * 1000
    repeat: false
    onTriggered: if (root.stillAway()) root.askWatching()
  }

  Timer {
    id: afterVideoTimer
    repeat: false
    onTriggered: root.beginAway()
  }

  // Only on while activity is in doubt. The two above report nothing more until their
  // whole wait has passed again; this one is ready for the next input after a second.
  IdleMonitor {
    id: doubtMonitor
    enabled: idleMonitor.enabled && root.activityInDoubt
    timeout: 1
    respectInhibitors: false
    onIsIdleChanged: if (!isIdle && root.activityInDoubt) root.handleActiveSignal()
  }

  Timer {
    id: ownDoingTimer
    interval: 3000
    repeat: false
  }

  Timer {
    id: doubtSettleTimer
    interval: 2500
    repeat: false
    // Not one quiet second since: somebody is moving.
    onTriggered: {
      if (!root.activityInDoubt || doubtMonitor.isIdle) return
      ownDoingTimer.stop()
      root.handleActiveSignal()
    }
  }

  Process {
    id: videoSceneProcess
    onExited: function(exitCode, exitStatus) {
      root.logEvent("process-exit", "video-scene exitCode=" + exitCode + " status=" + exitStatus)
      if (root.idledThisCycle || !root.idleEnabled || !root.idleTimersEnabled || !awayMonitor.isIdle) return
      // Played round (0) or left alone (4): look again later, the hold may outlast the video.
      if (exitStatus === 0 && (exitCode === 0 || exitCode === 4)) root.holdForVideo()
      // No video (3), or no sensible answer: the idle runs.
      else if (!idleMonitor.isIdle) root.startIdleCycle()
    }
  }

  Timer {
    id: screensaverTimer
    repeat: false
    onTriggered: if (root.screensaverEnabled) root.launchScreensaver()
  }

  Timer {
    id: lockTimer
    repeat: false
    onTriggered: if (root.idleEnabled && root.idledThisCycle && root.lockEnabled) root.unlessWatching("lock")
  }

  Timer {
    id: screenOffTimer
    repeat: false
    onTriggered: root.unlessWatching("screenOff")
  }

  // A lock taken in the dark can light the screens.
  Timer {
    id: darkAgainTimer
    interval: 2000
    repeat: false
    onTriggered: {
      if (!root.screenOff) return
      ownDoingTimer.restart()
      root.runProcess(screenOffProcess, "screen-off", "exec omarchy-brightness-display off")
    }
  }

  Process {
    id: screenOffProcess
    onExited: function(exitCode, exitStatus) {
      if (root.screenOff) ownDoingTimer.restart()
      root.logEvent("process-exit", "screen-off exitCode=" + exitCode + " status=" + exitStatus)
    }
  }

  Timer {
    id: screensaverLaunchGraceTimer
    interval: 3000
    repeat: false
    onTriggered: {
      // An app may hold the first monitor off while nobody is there. The scene opens no
      // window of the screensaver's class, so its lock must not be dropped for that.
      if (root.idleEnabled && root.idledThisCycle && root.screensaverStartedThisCycle && root.screensaverWindowCount === 0 && !idleMonitor.isIdle && !awayMonitor.isIdle) {
        root.cancelIdleCycle("screensaver-not-running")
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) { root.handleHyprlandEvent(event) }
  }

  Process {
    id: screensaverProcess
    onExited: function(exitCode, exitStatus) { root.logEvent("process-exit", "screensaver exitCode=" + exitCode + " status=" + exitStatus) }
  }
  Process {
    id: lockProcess
    onExited: function(exitCode, exitStatus) {
      root.logEvent("process-exit", "lock exitCode=" + exitCode + " status=" + exitStatus)
      if (root.screenOff || screenOffTimer.running) ownDoingTimer.restart()
      if (root.screenOff) darkAgainTimer.restart()
      if (!IdleModel.shouldRetryLock(exitCode, exitStatus, root.lockRetried)) return
      root.lockRetried = true
      Qt.callLater(function() { root.runProcess(lockProcess, "lock-retry", "omarchy-system-lock") })
    }
  }
  Process {
    id: wakeProcess
    onExited: function(exitCode, exitStatus) { root.logEvent("process-exit", "wake exitCode=" + exitCode + " status=" + exitStatus) }
  }

  Process {
    id: stayAwakeStateProbe
    command: ["bash", "-c", "mkdir -p \"$HOME/.local/state/omarchy/indicators\"; if [[ -f $HOME/.local/state/omarchy/indicators/stay-awake ]]; then echo yes; else echo no; fi"]
    stdout: SplitParser {
      onRead: function(line) { root.applyStayAwake(String(line).trim() === "yes", false, "state-file") }
    }
    onExited: function() { stayAwakeStateDirWatcher.reload() }
  }

  Process {
    id: stayAwakeStateWriter
    onExited: function() {
      if (root.hasPendingStayAwakePersist) {
        var pending = root.pendingStayAwakePersist
        root.hasPendingStayAwakePersist = false
        root.persistStayAwake(pending)
        return
      }

      root.refreshStayAwakeState()
    }
  }

  FileView {
    id: stayAwakeStateDirWatcher
    path: root.stayAwakeStateDir
    watchChanges: true
    printErrors: false
    onFileChanged: root.refreshStayAwakeState()
  }

  Component.onCompleted: {
    logEvent("service-ready")
    refreshStayAwakeState()
  }

  IpcHandler {
    target: "idle"

    function status(): string {
      return root.statusJson()
    }

    function debug(): string {
      return root.statusJson()
    }

    function enable(): string {
      return root.setIdleEnabled(true)
    }

    function disable(): string {
      return root.setIdleEnabled(false)
    }

    function toggle(): string {
      return root.setIdleEnabled(!root.idleEnabled)
    }
  }
}
