#!/usr/bin/env python3
"""Reading the settings: new, old and broken ones, and the times made from them."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

CLI = Path(__file__).resolve().parents[2] / "bin/scenesaver"
bad = 0


def ask(config, *args):
    with tempfile.TemporaryDirectory() as home:
        if config is not None:
            path = Path(home) / ".config/scenesaver/config.json"
            path.parent.mkdir(parents=True)
            path.write_text(config if isinstance(config, str) else json.dumps(config))
        env = dict(os.environ, HOME=home, XDG_RUNTIME_DIR=home)
        return subprocess.run([sys.executable, "-B", str(CLI), *args], env=env, capture_output=True, text=True, timeout=20)


def check(name, got, want):
    global bad
    if got != want:
        bad += 1
        print(f"settings: FAILED {name}: got {got}, wanted {want}")


def times(config):
    return json.loads(ask(config, "timeouts").stdout)


# what was picked when they were still called wallpapers
old = json.loads(ask({"wallpapers": {"snow": {"set": {"wind": "stormy"}, "speed": 2}}}, "get").stdout)
check("picks from before the new name", [old["vivariums"].get("snow"), "wallpapers" in old], [{"set": {"wind": "stormy"}, "speed": 2}, False])


def got(config, *keys):
    cfg = json.loads(ask(config, "get").stdout)
    return [cfg[k] for k in keys]


usual = {"plugged": {"screensaver": 300, "lock": 720, "screenOff": 0, "sleep": 0},
         "battery": {"screensaver": 150, "lock": 270, "screenOff": 0, "sleep": 60}}
check("no file", times(None), usual)
check("not JSON", times("{"), usual)
check("not an object", times("[1]"), usual)
check("bad values", times({"pluggedLock": -1, "batteryLock": "soon", "pluggedOff": float("nan"), "batteryStart": None}), usual)
check("new settings", times({"pluggedShow": "none", "pluggedLock": 0, "pluggedOff": 20, "batteryShow": "snow",
                             "batteryStart": 1, "batteryLock": 2.5, "batteryOff": 3, "batterySleep": 0}),
      {"plugged": {"screensaver": 0, "lock": 0, "screenOff": 1200, "sleep": 0},
       "battery": {"screensaver": 60, "lock": 150, "screenOff": 180, "sleep": 0}})
keys = ("pluggedShow", "pluggedStart", "batteryShow", "lockWaits")
old = {"enabled": True, "scene": "burrow", "startMinutes": 7, "lockMinutes": 0}
check("old, never locks itself", got(old, *keys), ["burrow", 7, "stock", True])
check("old, locks after an hour", got({**old, "lockMinutes": 60}, *keys), ["burrow", 7, "stock", False])
check("old, lock time not set", got({"scene": "snow"}, *keys), ["snow", 5, "stock", False])
check("old, switched off", got({**old, "enabled": False}, *keys), ["stock", 7, "stock", True])
check("new wins over old", got({**old, "pluggedShow": "wet", "lockWaits": False}, *keys), ["wet", 7, "stock", False])
print("settings: " + ("FAILED" if bad else "ok"))
sys.exit(bool(bad))
