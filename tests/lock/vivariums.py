#!/usr/bin/env python3
"""vivarium.json: what is refused, what is kept, and that broken ones do no harm.
With the box built (box/build.sh) also that scripts that hang or pry are stopped."""

import json
import os
import shutil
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
    check(f"refuses {word}, and says why ({got})", any(word in line for line in got))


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
says(lambda w: w.update(about='<img src="https://example.com/a.png">'), "web page")
says(lambda w: w["settings"][1]["options"][0].update(label="<b>A</b>"), "web page")
says(lambda w: w["settings"][1]["options"][0].update(label="A" * 31), "at most 30")
says(lambda w: w["settings"][0].update(unit="u" * 13), "at most 12")
says(lambda w: w.update(uses=["play"], controls=[["Mouse", "m" * 61]]), "at most 60")
check("a heart is fine", W.problems(dict(base, about="I <3 flies, 2 < 3.")), [])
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
    # no links: in a folder from somebody else they could point anywhere
    linked = folder.parent / "linked"
    (folder / "preview.png").write_bytes(b"x")
    for name in ("scene.js", "vivarium.json", "preview.png"):
        shutil.copytree(folder, linked)
        (linked / name).unlink()
        (linked / name).symlink_to(folder / name)
        check(f"a linked {name} is refused", W.read(linked)[0], None)
        if name == "scene.js" and W.CHECKER.is_file():
            check("by the box as well", b"only a link" in subprocess.run([str(W.CHECKER), str(linked), "--seconds", "1"], capture_output=True).stdout)
        shutil.rmtree(linked)
    (folder / "preview.png").unlink()
    linked.symlink_to(folder)
    check("a linked folder is refused", "linked" in [b["id"] for b in json.loads(run("status").stdout)["broken"]])
    check("and by the checker", "is a link" in run("check", str(linked), "--seconds", "1").stdout)
    linked.unlink()
    check("a number has to be one", "takes a number" in run("check", "my-test", "--seconds", "soon").stderr)
    shutil.copytree(folder, linked)
    (linked / "vivarium.json").write_text("[" * 100000)
    check("one nested without end is refused", W.read(linked)[0], None)
    (linked / "vivarium.json").unlink()
    os.mkfifo(linked / "vivarium.json")
    check("a pipe is not waited for", W.read(linked)[0], None)
    shutil.rmtree(linked)
    run("look", "snow", "Blizzard")
    run("tune", "snow", "speed", "4")
    snow = next(s for s in json.loads(run("status").stdout)["scenes"] if s["id"] == "snow")
    check("a look and a speed of its own", [snow["look"], snow["own"]], ["Blizzard", {"speed": 4}])
    check("a wrong value is refused", run("tune", "snow", "flakes", "blue").returncode, 2)
    run("look", "snow")
    if W.CHECKER.is_file():
        check("the starter passes", run("check", "my-test", "--seconds", "3").returncode, 0)
        check("Ants passes", run("check", "ants", "--seconds", "3").returncode, 0)
        # Halfway into the dark, a piece of the desktop is as dark as the desktop round it: put
        # back where it came from, whole, see-through or cleared, it cannot be told apart.
        told = json.loads((folder / "vivarium.json").read_text())
        (folder / "vivarium.json").write_text(json.dumps({**told, "start": "quiet", "sees": "picture"}))

        def light(code, speed="90"):
            (folder / "scene.js").write_text("// many glow mood grass takeover\nfunction frame() { draw.rect(0, 0, 1, 1, '#000000'); " + code + " }")
            out = Path(home) / "seen.ppm"
            out.unlink(missing_ok=True)
            run("check", "my-test", "--seconds", "10", "--speed", speed, "--picture", str(out))
            return out.read_bytes()[-1600 * 900 * 3:]

        def apart(one, other):
            return max(abs(p - q) for p, q in zip(one, other))
        day, dark = light("", "1"), light("")
        check("the desktop is half dark by then", 0.45 < sum(dark) / sum(day) < 0.55)
        for name, code in {"a piece of the desktop": "draw.screen(200, 100, 900, 600, 200, 100)", "a see-through piece": "draw.screen(200, 100, 900, 600, 200, 100, 900, 600, 0.5)"}.items():
            check(f"{name} darkens with it", apart(light(code), dark) <= 3)
        # Cleared, the words are gone: look at the page where there never were any.
        cleared, bare = light("draw.wipe(0, 0, w.width, w.height)"), [(y * 1600 + x) * 3 for x, y in ((70, 80), (500, 820), (930, 80), (1500, 700))]
        check("a cleared place darkens with it", all(apart(cleared[i:i + 3], dark[i:i + 3]) <= 3 for i in bare))
        # Opened at once, or with a scene that fiddles with the facts: by the end the desktop is gone.
        for start in ("quiet", "open"):
            (folder / "vivarium.json").write_text(json.dumps({**told, "start": start, "sees": "picture"}))
            end = light("w.overDesktop = false; w.takeover = 0; draw.screen(0, 0, w.width, w.height, 0, 0)", "130")
            check(f"nothing of the desktop is left at the end ({start})", max(end), 0)
        grow = "for (var i = 0; i < 9000; i++) draw.circle(5, 5, 2, '#ffffff')"
        grab = "var got; var P = Object.getPrototypeOf(Float32Array.prototype), was = Object.getOwnPropertyDescriptor(P, 'buffer').get; Object.defineProperty(P, 'buffer', { get: function () { got = new Uint8Array(was.call(this)); var f = new Real(was.call(this)); %s; return was.call(this) } })\n"
        odd = {"a picture that is not there": "f[0] = 6; f[1] = 1e6", "a picture below none": "f[0] = 6; f[1] = -5", "far too many corners": "f[0] = 1; f[1] = 1e9", "too few corners": "f[0] = 1; f[1] = -400",
               "an unknown command": "f[0] = 77", "a number that is not one": "f[3] = 0 / 0"}
        for name, code in odd.items():
            (folder / "scene.js").write_text("// many glow mood grass\nvar Real = Float32Array\n" + grab % code + "Float32Array = function () { throw 1 }; Real.prototype.set = function () { throw 1 }\nfunction frame() { " + grow + " }")
            said = run("check", "my-test", "--seconds", "1")
            check(f"{name} is stopped, and does no harm", [said.returncode, "it drew something" in said.stdout, "crashed" in said.stdout], [1, True, False])
        (folder / "vivarium.json").write_text(json.dumps({**told, "sees": "nothing"}))
        (folder / "scene.js").write_text("// many glow mood grass takeover\nfunction frame() { draw.clear('#000000'); w.videos.length }")
        check("one that sees nothing cannot ask about videos", "w.videos" in run("check", "my-test", "--seconds", "1").stdout)
        for name, code in {"never stops telling what is wrong": "function frame() { var e = new Error('x'); e.toString = function () { while (true) {} }; Object.defineProperty(e, 'stack', { get: e.toString }); throw e }",
                           "never stops handing over": "Object.defineProperty(Object.getPrototypeOf(Float32Array.prototype), 'buffer', { get: function () { while (true) {} } })\nfunction frame() { draw.clear('#000000') }",
                           "has too many pictures": "var a = new Uint8ClampedArray(2048 * 2048 * 4)\nfunction frame() { for (var i = 0; i < 40; i++) draw.pixels('p' + i, 2048, 2048, a, 0, 0, 9, 9) }",
                           "hangs": "function frame() { while (true) {} }", "reads files": "function frame() { draw.image('../../x.png', 0, 0, 9, 9) }",
                           "goes online": "function start() { new XMLHttpRequest() } function frame() { draw.clear('#000000') }",
                           "draws nowhere": "function frame() { draw.circle(NaN, 0, 5, '#ffffff') }", "is not JavaScript": "function frame( {"}.items():
            (folder / "scene.js").write_text("// many glow mood grass\n" + code)
            check(f"one that {name} is stopped", run("check", "my-test", "--seconds", "1").returncode, 1)
    else:
        bad += 1
        print("vivariums: FAILED, the box is not built, so nothing could be run in it: box/build.sh")
print("vivariums: " + ("FAILED" if bad else "ok"))
sys.exit(1 if bad else 0)
