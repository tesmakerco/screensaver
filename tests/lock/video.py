#!/usr/bin/env python3
"""What counts as somebody watching a video. hyprctl and pactl are stand-ins."""

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

CLI = Path(__file__).resolve().parents[2] / "bin/scenesaver"
MONITOR = {"name": "T-1", "width": 1000, "height": 500, "scale": 1, "x": 0, "y": 0, "activeWorkspace": {"id": 1}, "reserved": [0, 0, 0, 0]}
bad = 0


def run(command, window, sound, locked=False, config="{}", scene=False, under=None):
    """`sound` "broken" is a pactl that fails. The exit code (with `scene`, also whether a scene started; with `under`, after a scene was started by hand while that sound played) with one window (pid 4242) and, unless sound is None, a stream."""
    client = {"class": "x", "pid": 4242, "address": "0x1", "at": [0, 0], "size": [400, 300], "workspace": {"id": 1},
              "fullscreen": 0, "inhibitingIdle": False, **window}
    streams = [] if sound in (None, "broken") else [{"corked": sound == "paused", "properties": {"application.process.id": "4242"}}]
    with tempfile.TemporaryDirectory() as tmp:
        home = Path(tmp)
        (home / ".config/scenesaver").mkdir(parents=True)
        (home / ".config/scenesaver/config.json").write_text(config)
        (home / "bin").mkdir()
        for name, text in {
                "hyprctl": f"case \"$*\" in *monitors*) echo '{json.dumps([MONITOR])}';; *clients*) echo '{json.dumps([client])}';; *) echo '[]';; esac",
                "pactl": "echo 'Connection refused'; exit 1" if sound == "broken" else f"echo '{json.dumps(streams)}'", "grim": "exit 1", "qs": "touch $HOME/started; exec sleep 3",
                "omarchy-system-lock": "touch $HOME/locks", "omarchy-shell": "echo false",
                "omarchy-hyprland-session-locked": f"exit {0 if locked else 1}"}.items():
            (home / "bin" / name).write_text("#!/bin/sh\n" + text + "\n")
            (home / "bin" / name).chmod(0o755)
        cli = home / "bin/scenesaver"
        cli.write_text(CLI.read_text().replace("/sys/class/power_supply", "/nonexistent"))
        env = dict(os.environ, HOME=tmp, XDG_RUNTIME_DIR=tmp, PATH=f"{home}/bin:{os.environ['PATH']}")
        if under is not None:
            sounds = home / "bin/pactl"
            now = sounds.read_text()
            sounds.write_text(now.replace(json.dumps(streams), json.dumps([{**s, "corked": under == "paused"} for s in streams])))
            subprocess.run([sys.executable, "-B", str(cli), "start", "snow"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)
            time.sleep(1.5)
            sounds.write_text(now)
            if not (home / "started").exists():
                return "no scene came up"
        code = subprocess.run([sys.executable, "-B", str(cli), command], env=env, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, timeout=30).returncode
        if not scene and under is None:
            return code
        if scene:
            time.sleep(1.5)
        started = (home / "started").exists()
        subprocess.run([sys.executable, "-B", str(cli), "stop"], env=env, capture_output=True, timeout=30)
        return (code, started) if scene else code


def check(name, got, want):
    global bad
    if got != want:
        bad += 1
        print(f"video: FAILED {name}: {got}, wanted {want}")


plex = {"class": "tv.plex.Plex"}
full = {"fullscreen": 2, "size": [1000, 500]}
holds = {"inhibitingIdle": True}
YES, NO = 0, 1
for name, window, sound, want in (
        ("Plex full screen", {**plex, **full}, "on", YES),
        ("Plex in a window", plex, "on", YES),
        ("Plex paused", {**plex, **full}, "paused", NO),
        ("Plex with nothing playing", plex, None, NO),
        ("Plex on another workspace", {**plex, "workspace": {"id": 2}}, "on", NO),
        ("a full-screen game with sound", {"class": "game", **full}, "on", NO),
        ("a full-screen game that holds the screen awake", {"class": "game", **full, **holds}, "on", YES),
        ("a full-screen window without sound", {"class": "game", **full}, None, NO),
        ("a browser video", {"class": "chromium", **holds}, "on", YES),
        ("a browser video, muted", {"class": "chromium", **holds}, None, YES),
        ("music in a browser", {"class": "chromium"}, "on", NO),
        ("a call in a chat app's window", {"class": "vesktop"}, "on", NO),
        ("Claude working", {"class": "com.anthropic.Claude", **holds}, None, NO),
        ("Claude working, sound unreadable", {"class": "com.anthropic.Claude", **holds}, "broken", NO),
        ("a browser video, sound unreadable", {"class": "chromium", **holds}, "broken", YES)):
    check(name, run("watching", window, sound), want)
check("locked", run("watching", {**plex, **full}, "on", locked=True), NO)
snow, over = '{"pluggedShow": "snow"}', '{"pluggedShow": "snow", "overVideo": true}'
tube = {"class": "chromium", **holds}
check("the idle leaves a film alone", run("idle-start", {**plex, **full}, "on", config=snow, scene=True), (0, False))
check("the idle with the film paused", run("idle-start", {**plex, **full}, "paused", config=snow, scene=True), (0, True))
check("video-start, video in a window", run("video-start", tube, "on", config=snow, scene=True), (4, False))
check("the same with overVideo", run("video-start", tube, "on", config=over, scene=True), (0, True))
check("overVideo, full screen", run("video-start", {**tube, **full}, "on", config=over, scene=True), (4, False))
check("nothing comes up for none", run("idle-start", {}, None, config='{"pluggedShow": "none"}', scene=True), (0, False))
check("a video behind a scene", run("watching", plex, "on", under="paused"), NO)
check("a video the scene leaves clear", run("watching", plex, "on", under="on"), YES)
check("lock-due without a scene never says it locked", run("lock-due", {**plex, **full}, "on"), 1)
check("video-start, Claude working", run("video-start", {"class": "com.anthropic.Claude", **holds}, None, config=snow, scene=True), (3, False))
check("video-start, Claude working, sound unreadable", run("video-start", {"class": "com.anthropic.Claude", **holds}, "broken", config=snow, scene=True), (3, False))
print("video: " + ("FAILED" if bad else "ok"))
sys.exit(bool(bad))
