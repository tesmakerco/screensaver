#!/usr/bin/env python3
"""vivarium.json: what is refused, what is kept, and that broken ones do no harm.
With the box built (box/build.sh) also that scripts that hang or pry are stopped."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "bin"))
import vivariums as W      # noqa: E402

bad = 0


def check(name, got, want=True):
    global bad
    if got != want:
        bad += 1
        print(f"vivariums: FAILED {name}: got {got}, wanted {want}")


base = {"format": 1, "name": "Test", "about": "A test.", "settings": [
    {"id": "many", "type": "slider", "name": "Flies", "default": 5, "min": 0, "max": 10},
    {"id": "guns", "type": "many", "name": "Guns", "default": ["a"], "least": 1, "options": [{"value": "a", "label": "A"}, {"value": "b", "label": "B"}]},
    {"id": "tone", "type": "colour", "name": "Tone", "default": "#ffffff", "was": ["color"]}],
    "looks": [{"name": "Lots", "set": {"many": 10}}]}


def says(change, word):
    w = json.loads(json.dumps(base))
    change(w)
    got = W.problems(w)
    check(f"refuses {word}", any(word in line for line in got) or got)


check("a right one", W.problems(base), [])
says(lambda w: w.update(name="N" * 25), "at most 24")
says(lambda w: w.update(file="Snow.qml"), "file")
says(lambda w: w.update(sees="everything"), "sees")
says(lambda w: w.update(uses=["play"]), "controls")
says(lambda w: w.update(goal="Win."), "needs \"play\"")
says(lambda w: w.update(tips=["t"] * 7), "at most 6")
says(lambda w: w["settings"][0].update(name="Lock after"), "every vivarium")
says(lambda w: w["settings"][0].update(default=11), "default")
says(lambda w: w["settings"][0].update(id="guns"), "twice")
says(lambda w: w["settings"][1].update(default=[]), "default")
says(lambda w: w["looks"][0]["set"].update(nope=1), "nope")
says(lambda w: w["looks"][0]["set"].update(many=99), "cannot be")
for odd in (None, [], "x", {"settings": [3]}, {"settings": {"a": 1}}, {"looks": [1]}):
    check(f"survives {odd}", bool(W.problems(odd)))

w = dict(base, id="test")
check("nothing picked", W.settle(w, {}), {"many": 5, "guns": ["a"], "tone": "#ffffff"})
check("what no longer fits goes back", W.settle(w, {"set": {"many": 99, "guns": ["gone"], "tone": "red"}}), {"many": 10, "guns": ["a"], "tone": "#ffffff"})
check("a renamed one is kept", W.settle(w, {"set": {"color": "#000000"}})["tone"], "#000000")
check("only what differs is saved", W.keep(w, {"many": 5, "guns": ["b"], "tone": "#ffffff"}), {"guns": ["b"]})
check("a look is known", W.look_now(w, {"many": 10, "guns": ["a"], "tone": "#ffffff"}), "Lots")
check("somebody's own mix", W.look_now(w, {"many": 9, "guns": ["a"], "tone": "#ffffff"}), None)
for name in W.ORDER:
    check(f"{name} is right", W.read(W.BUILT_IN / name, True)[1], [])

with tempfile.TemporaryDirectory() as home:
    env = dict(os.environ, HOME=home, XDG_RUNTIME_DIR=home)

    def run(*args):
        return subprocess.run([sys.executable, "-B", str(ROOT / "bin/scenesaver"), *args], env=env, capture_output=True, text=True, timeout=100)
    folder = Path(run("new", "My Test").stdout.strip())
    check("new makes one", folder.name, "my-test")
    (folder.parent / "odd").mkdir()
    (folder.parent / "odd/vivarium.json").write_text("{")
    got = json.loads(run("status").stdout)
    check("it is in the applet", "my-test" in [s["id"] for s in got["scenes"]])
    check("the broken one is named", [b["id"] for b in got["broken"]], ["odd"])
    run("look", "snow", "Blizzard")
    run("tune", "snow", "speed", "4")
    snow = next(s for s in json.loads(run("status").stdout)["scenes"] if s["id"] == "snow")
    check("a look and a speed of its own", [snow["look"], snow["own"]], ["Blizzard", {"speed": 4}])
    check("a wrong value is refused", run("tune", "snow", "flakes", "blue").returncode, 2)
    run("look", "snow")
    if W.CHECKER.is_file():
        check("the starter passes", run("check", "my-test", "--seconds", "3").returncode, 0)
        check("Ants passes", run("check", "ants", "--seconds", "3").returncode, 0)
        for name, code in {"hangs": "function frame() { while (true) {} }", "reads files": "function frame() { draw.image('../../x.png', 0, 0, 9, 9) }",
                           "goes online": "function start() { new XMLHttpRequest() } function frame() { draw.clear('#000000') }",
                           "draws nowhere": "function frame() { draw.circle(NaN, 0, 5, '#ffffff') }", "is not JavaScript": "function frame( {"}.items():
            (folder / "scene.js").write_text("// many glow mood grass\n" + code)
            check(f"one that {name} is stopped", run("check", "my-test", "--seconds", "1").returncode, 1)
    else:
        print("vivariums: the box is not built, so nothing was run in it")
print("vivariums: " + ("FAILED" if bad else "ok"))
sys.exit(1 if bad else 0)
