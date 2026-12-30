#!/usr/bin/env python3
"""scenesaver-power's reading and writing of the idle times. Touches nothing real."""

import json
import runpy
import sys
import tempfile
from pathlib import Path

here = Path(__file__).resolve()
mod = runpy.run_path(str(here.parents[3] / "bin/scenesaver-power"))
read, idle, defaults = mod["read_timeouts"], mod["with_idle"], mod["DEFAULTS"]
bad = 0


def check(name, got, want):
    global bad
    if got != want:
        bad += 1
        print(f"power: FAILED {name}: got {got!r}, wanted {want!r}")


good = {"plugged": {"screensaver": 300, "lock": 0, "screenOff": 900, "sleep": 0},
        "battery": {"screensaver": 150, "lock": 270, "screenOff": 0, "sleep": 60}}
with tempfile.TemporaryDirectory() as tmp:
    cli = Path(tmp) / "scenesaver"
    read.__globals__["SCENE_CLI"] = cli
    read.__globals__["print"] = lambda *a, **k: None
    check("no scenesaver", read(), (defaults, False))
    for name, code, out, want in (
            ("the applet's times, lock never", 0, json.dumps(good), (good, True)),
            ("a failure", 1, json.dumps(good), (defaults, False)),
            ("not JSON", 0, "oops", (defaults, False)),
            ("a missing time", 0, '{"plugged": {}, "battery": {}}', (defaults, False)),
            ("a time below 0", 0, json.dumps(good).replace("900", "-9"), (defaults, False))):
        cli.write_text(f"#!/bin/sh\necho '{out}'\nexit {code}\n")
        cli.chmod(0o755)
        check(name, read(), want)

text = '{\n  "a": 1,\n  "idle": {\n    "screensaver": 600,\n    "lock": 720\n  },\n  "b": [2]\n}\n'
new = idle(text, good["plugged"])
check("the idle block", json.loads(new), {"a": 1, "idle": {"screensaver": 300, "lock": 0, "screenOff": 900}, "b": [2]})
check("the rest as it was", (new.split('"idle"')[0], new.split("}", 1)[1]), (text.split('"idle"')[0], text.split("}", 1)[1]))
check("nothing to change", idle(new, good["plugged"]), new)
print("power: " + ("FAILED" if bad else "ok"))
sys.exit(bool(bad))
