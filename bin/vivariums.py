"""Vivariums: what each one says about itself (vivarium.json), and what is set on it.

The launcher, the applet and the checker all go by this file. Built-in vivariums are
in ../vivariums; the ones people and agents make are in ~/.local/share/scenesaver/vivariums.
Guide: ../vivariums/README.md
"""

import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
BUILT_IN = HERE / "vivariums"
MINE = Path.home() / ".local/share/scenesaver/vivariums"
CHECKER = HERE / "box/bin/wallpaper-check"
FORMAT = 1
ORDER = ["snow", "wet", "burrow"]
TAKEN = {"auto", "shuffle", "wallpaper", "stock", "none", "template"}
ICON = "\uf0d0"

KEYS = {"format", "name", "by", "version", "about", "start", "sees", "uses", "goal", "controls", "tips", "settings", "looks"}
OURS = {"file", "icon", "months", "pace"}       # only the built-in ones
SETTING = {"id", "type", "name", "note", "default", "was"}
EXTRA = {"switch": set(), "slider": {"min", "max", "step", "unit"}, "choice": {"options"},
         "many": {"options", "least"}, "colour": set(), "text": {"longest"}}
# What the applet already sets for every vivarium. One that had its own would have two
# switches for the same thing, and only one of them would work.
HOUSE = re.compile(r"\b(lock(s|ed|ing)?|password|screen (off|dark)|sleep(s|ing)?|battery|plugged|idle|start(s)? after|"
                   r"takeover|take over speed|speed of (the )?takeover|play after|interactive after|while (a )?(film|video))\b", re.I)
COLOUR = re.compile(r"#[0-9a-fA-F]{6}")
NAME = re.compile(r"[a-z][a-z0-9-]{1,31}")
KEY = re.compile(r"[a-zA-Z][a-zA-Z0-9]{0,31}")


MARKUP = re.compile(r"<\s*[a-zA-Z/!?]")


def strings(v):
    """Every string anywhere in it."""
    if isinstance(v, str):
        yield v
    elif isinstance(v, (list, dict)):
        for one in ([*v, *v.values()] if isinstance(v, dict) else v):
            yield from strings(one)


def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and abs(v) < 1e9


def values_of(s):
    return [o["value"] for o in s["options"]]


def fit(s, v):
    """The value as this setting can hold it, or None."""
    kind = s["type"]
    if kind == "switch":
        return v if isinstance(v, bool) else None
    if kind == "slider":
        if not is_num(v):
            return None
        step = s.get("step", 1)
        v = s["min"] + round((min(max(v, s["min"]), s["max"]) - s["min"]) / step) * step
        v = round(min(v, s["max"]), 6)
        return int(v) if float(v).is_integer() else v
    if kind == "choice":
        return v if isinstance(v, str) and v in values_of(s) else None
    if kind == "many":
        if not isinstance(v, list):
            return None
        kept = [o for o in values_of(s) if o in v]
        return kept if len(kept) >= s.get("least", 0) else None
    if kind == "colour":
        return v.lower() if isinstance(v, str) and COLOUR.fullmatch(v) else None
    if kind == "text":
        return v[:s.get("longest", 40)] if isinstance(v, str) else None
    return None


def read_value(s, raw):
    """What someone typed, or the applet sent, as a value for fit()."""
    if s["type"] == "text":
        return raw
    if s["type"] == "switch":
        return {"true": True, "on": True, "yes": True, "1": True, "false": False, "off": False, "no": False, "0": False}.get(raw.lower())
    if s["type"] == "slider":
        try:
            return float(raw)
        except ValueError:
            return None
    if s["type"] == "many":
        try:
            return json.loads(raw) if raw.startswith("[") else [p.strip() for p in raw.split(",") if p.strip()]
        except ValueError:
            return None
    return raw


def problems(w, ours=False):
    """Everything wrong with a vivarium.json, in words its maker can act on."""
    bad = []
    if not isinstance(w, dict):
        return ["vivarium.json must hold one { ... }"]
    if w.get("format") != FORMAT:
        bad.append(f'"format" must be {FORMAT}')
    for key in sorted(set(w) - KEYS - (OURS if ours else set())):
        bad.append(f'"{key}" is not something a vivarium.json can say' + (" (only the built-in ones)" if key in OURS else ""))

    if any(MARKUP.search(t) for t in strings(w)):
        bad.append('no "<" straight before a letter: words are shown as they are, not as a web page')

    def words(key, most, needed=True):
        v = w.get(key)
        if v is None and not needed:
            return
        if not isinstance(v, str) or not v.strip():
            bad.append(f'"{key}" is missing')
        elif len(v) > most:
            bad.append(f'"{key}" is {len(v)} letters, at most {most} fit in the applet')
    words("name", 24)
    words("about", 140)
    words("by", 40, False)
    if not isinstance(w.get("version", 1), int):
        bad.append('"version" is a whole number')
    for key, can in (("start", ("open", "quiet")), ("sees", ("nothing", "shapes", "picture"))):
        if w.get(key, can[0]) not in can:
            bad.append(f'"{key}" is one of ' + ", ".join(can))
    uses = w.get("uses", [])
    if not isinstance(uses, list) or any(u not in ("takeover", "play") for u in uses):
        bad.append('"uses" is a list of "takeover" and "play", or empty')
        uses = []
    controls = w.get("controls", [])
    if not isinstance(controls, list) or any(not (isinstance(c, list) and len(c) == 2 and all(isinstance(t, str) for t in c)) for c in controls):
        bad.append('"controls" is a list of pairs such as ["Mouse", "steer"]')
    elif controls and "play" not in uses:
        bad.append('it has "controls", so "uses" needs "play"')
    elif "play" in uses and not controls:
        bad.append('it can be played, so "controls" has to say how')

    words("goal", 90, False)
    tips = w.get("tips", [])
    if not isinstance(tips, list) or len(tips) > 6 or any(not isinstance(t, str) or not 0 < len(t) <= 100 for t in tips):
        bad.append('"tips" is a list of at most 6 lines, each at most 100 letters')
    if isinstance(controls, list) and len(controls) > 10:
        bad.append("at most 10 controls fit in How to play")
    elif isinstance(controls, list) and any(isinstance(t, str) and len(t) > 60 for c in controls if isinstance(c, list) for t in c):
        bad.append('"controls": each part is at most 60 letters')
    if (tips or w.get("goal")) and "play" not in uses:
        bad.append('it has a "goal" or "tips", so "uses" needs "play"')

    settings, seen = w.get("settings", []), set()
    if not isinstance(settings, list):
        bad.append('"settings" is a list')
        settings = []
    if len(settings) > 16:
        bad.append("at most 16 settings: nobody reads more")
    for i, s in enumerate(settings):
        if not isinstance(s, dict):
            bad.append(f"setting {i + 1} must be one {{ ... }}")
            continue
        at = f'setting "{s.get("id", i + 1)}"'
        if not isinstance(s.get("id"), str) or not KEY.fullmatch(s["id"]):
            bad.append(f"{at}: the id is letters and numbers, starting with a letter")
        elif s["id"] in seen:
            bad.append(f"{at} is there twice")
        seen.add(str(s.get("id")))
        kind = s.get("type")
        if kind not in EXTRA:
            bad.append(f"{at}: the type is one of " + ", ".join(EXTRA))
            continue
        for key in sorted(set(s) - SETTING - EXTRA[kind]):
            bad.append(f'{at}: a {kind} has no "{key}"')
        name, note = s.get("name"), s.get("note", "")
        if not isinstance(name, str) or not name.strip() or len(name) > 30:
            bad.append(f"{at}: needs a name of at most 30 letters")
        elif HOUSE.search(name):
            bad.append(f'{at}: "{name}" is set for every vivarium by the applet, leave it out')
        if not isinstance(note, str) or len(note) > 110:
            bad.append(f"{at}: the note is at most 110 letters")
        was = s.get("was", [])
        if not isinstance(was, list) or any(not isinstance(k, str) for k in was):
            bad.append(f'{at}: "was" is a list of the ids it had before')
        if kind == "slider":
            lo, hi, step = s.get("min"), s.get("max"), s.get("step", 1)
            if not (is_num(lo) and is_num(hi) and is_num(step) and lo < hi and 0 < step <= hi - lo):
                bad.append(f"{at}: needs min, max and step that make sense")
                continue
            if not isinstance(s.get("unit", ""), str) or len(s.get("unit", "")) > 12:
                bad.append(f'{at}: "unit" is at most 12 letters')
        if kind in ("choice", "many"):
            opts = s.get("options")
            if not isinstance(opts, list) or len(opts) < 2 or any(
                    not (isinstance(o, dict) and set(o) == {"value", "label"} and isinstance(o["value"], str) and isinstance(o["label"], str)) for o in opts):
                bad.append(f'{at}: needs at least two options such as {{"value": "calm", "label": "Calm"}}')
                continue
            if any(not 0 < len(o["label"]) <= 30 for o in opts) or len(opts) > 20:
                bad.append(f"{at}: at most 20 options, each with a label of at most 30 letters")
            if len(set(values_of(s))) != len(opts):
                bad.append(f"{at}: two options have the same value")
            if kind == "many" and not (isinstance(s.get("least", 0), int) and 0 <= s.get("least", 0) <= len(opts)):
                bad.append(f'{at}: "least" is how many have to stay on')
                continue
        if kind == "text" and not (isinstance(s.get("longest", 40), int) and 1 <= s.get("longest", 40) <= 200):
            bad.append(f'{at}: "longest" is 1 to 200')
            continue
        if "default" not in s:
            bad.append(f"{at}: has no default")
        elif fit(s, s["default"]) != s["default"]:
            bad.append(f"{at}: the default {json.dumps(s['default'])} is not one of its own values")

    looks = w.get("looks", [])
    if not isinstance(looks, list):
        bad.append('"looks" is a list')
        looks = []
    if bad:
        return bad
    by_id, names = {s["id"]: s for s in settings}, set()
    for look in looks:
        if not (isinstance(look, dict) and set(look) == {"name", "set"} and isinstance(look["name"], str) and 0 < len(look["name"]) <= 20 and isinstance(look["set"], dict)):
            bad.append('a look is {"name": "Blizzard", "set": {"wind": "stormy"}}, its name at most 20 letters')
            continue
        if look["name"] in names:
            bad.append(f'two looks are called "{look["name"]}"')
        names.add(look["name"])
        for key, v in look["set"].items():
            if key not in by_id:
                bad.append(f'look "{look["name"]}" sets "{key}", which is not a setting')
            elif fit(by_id[key], v) != v:
                bad.append(f'look "{look["name"]}": {key} cannot be {json.dumps(v)}')
    return bad


def read(folder, ours=False):
    """(vivarium, problems) from a folder. Never raises. Follows no links: one from
    somebody else could point at any file of yours."""
    folder = Path(folder)
    links = [str(p.name) for p in (folder, *(folder / n for n in ("vivarium.json", "scene.js", "preview.jpg", "preview.png"))) if p.is_symlink()]
    if links:
        return None, [f"{links[0]} is a link. Put the real one there"]
    try:
        path = folder / "vivarium.json"
        if not path.is_file():      # a pipe would keep us waiting
            return None, ["there is no vivarium.json"]
        if path.stat().st_size > 200_000:
            return None, ["vivarium.json is over 200 KB"]
        w = json.loads(path.read_text())
    except OSError:
        return None, ["there is no vivarium.json"]
    except (ValueError, RecursionError) as e:
        return None, [f"vivarium.json is not JSON: {e}"]
    try:
        bad = problems(w, ours)
    except Exception as e:      # a shape nobody thought of
        bad = [f"vivarium.json cannot be read: {e}"]
    if not ours:
        if not NAME.fullmatch(folder.name) or folder.name in TAKEN or folder.name in ORDER:
            bad.append("the folder's name is its id: 2 to 32 small letters, numbers and dashes, and not one that is taken")
        if not (folder / "scene.js").is_file():
            bad.append("there is no scene.js")
    if bad:
        return None, bad
    w = dict(w, id=folder.name, label=w["name"], folder=str(folder), mine=not ours)
    w.setdefault("settings", [])
    w.setdefault("looks", [])
    w.setdefault("controls", [])
    w.setdefault("goal", "")
    w.setdefault("tips", [])
    w.setdefault("uses", [])
    w.setdefault("start", "open")
    w.setdefault("sees", "nothing")
    w.setdefault("icon", ICON)
    w.setdefault("months", [])
    if not ours:
        w["file"] = "Box.qml"
    for name in ("preview.jpg", "preview.png"):
        if (folder / name).is_file():
            w["preview"] = str(folder / name)
            break
    return w, []


def everything():
    """(vivariums, the ones that cannot be used). The built-in ones first."""
    good, broken = [], []
    for name in ORDER:
        w, bad = read(BUILT_IN / name, True)
        if w:
            good.append(w)
        else:
            broken.append({"id": name, "problem": bad[0]})
    # the built-in ones that run in the box, like anybody's
    for folder in sorted(p for p in BUILT_IN.iterdir() if p.is_dir() and p.name not in (*ORDER, "template")):
        w, bad = read(folder)
        if w:
            good.append(dict(w, mine=False))
    there = {w["id"] for w in good}
    try:
        folders = sorted(p for p in MINE.iterdir() if p.is_dir() and not p.name.startswith("."))[:500]
    except OSError:
        folders = []
    for folder in folders:
        w, bad = read(folder)
        if folder.name in there:
            w, bad = None, ["there is a built-in one of that name"]
        if w:
            good.append(w)
        else:
            broken.append({"id": folder.name, "problem": bad[0]})
    return good, broken


def clean(saved):
    """What the config holds under "vivariums", with anything odd left out."""
    out = {}
    for key, v in (saved if isinstance(saved, dict) else {}).items():
        if isinstance(key, str) and isinstance(v, dict):
            one = {"set": v["set"] if isinstance(v.get("set"), dict) else {}}
            for dial, (lo, hi) in {"speed": (0.25, 16), "interactiveMinutes": (0, 120)}.items():
                if is_num(v.get(dial)) and lo <= v[dial] <= hi:
                    one[dial] = v[dial]
            out[key] = one
    return out


def settle(w, saved):
    """Every setting's value: what was picked, where that still fits, else the maker's."""
    picked, out = saved.get("set", {}), {}
    for s in w["settings"]:
        v = None
        for key in [s["id"], *s.get("was", [])]:
            if key in picked:
                v = fit(s, picked[key])
                break
        out[s["id"]] = s["default"] if v is None else v
    return out


def keep(w, values):
    """Only what differs from the maker's own, so that a better default reaches everybody else."""
    return {s["id"]: values[s["id"]] for s in w["settings"] if values[s["id"]] != s["default"]}


def look_now(w, values):
    """The look these values make, "" for the maker's own, None for somebody's own mix."""
    base = {s["id"]: s["default"] for s in w["settings"]}
    if values == base:
        return ""
    return next((k["name"] for k in w["looks"] if {**base, **k["set"]} == values), None)


def make_new(name, into=None):
    """A folder to start from. Returns (folder, problem)."""
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    if not NAME.fullmatch(slug) or slug in TAKEN or slug in ORDER:
        return None, f'"{name}" does not work as a name: 2 to 32 letters, numbers and spaces, starting with a letter'
    folder = (into or MINE) / slug
    if folder.exists():
        return None, f"{folder} is there already"
    folder.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(BUILT_IN / "template", folder)
    path = folder / "vivarium.json"
    w = json.loads(path.read_text())
    w["name"] = name.strip()[:24]
    path.write_text(json.dumps(w, indent=2, ensure_ascii=False) + "\n")
    return folder, None


def world(w, values, width, height, **more):
    """What a made vivarium finds in `w` (box/prelude.js)."""
    return {"width": width, "height": height, "settings": values, "words": [], "windows": [], "videos": [],
            "screen": {"number": 0, "count": 1, "main": True}, **more}


def desk(width, height, path):
    """A made-up desktop for the checker: two windows with lines of writing.
    Returns its windows and words."""
    px, words = bytearray(bytes((26, 30, 38)) * (width * height)), []

    def box(x, y, w, h, colour):
        row = bytes(colour) * w
        for j in range(y, min(height, y + h)):
            px[(j * width + x) * 3:(j * width + x + w) * 3] = row
    wins = [[round(width * 0.04), round(height * 0.08), round(width * 0.5), round(height * 0.84)],
            [round(width * 0.57), round(height * 0.08), round(width * 0.39), round(height * 0.5)]]
    for k, (x, y, w, h) in enumerate(wins):
        box(x, y, w, h, (40, 44, 54) if k else (232, 230, 224))
        for n, j in enumerate(range(y + 24, y + h - 24, 26)):
            if n % 6 == 5:
                continue
            i = x + 24
            while i < x + w - 120:
                long = 30 + (i * 7 + j * 13) % 70
                box(i, j, long, 11, (190, 196, 210) if k else (70, 72, 80))
                words.append({"x": i, "y": j, "w": long, "h": 11})
                i += long + 12
    Path(path).write_bytes(b"P6\n%d %d\n255\n" % (width, height) + px)
    return wins, words


def check(target, seconds=30, play=None, picture=None, sets=(), look=None, speed=4, size=(1600, 900)):
    """Reads and runs a vivarium. Returns (lines to show, all well)."""
    folder = Path(target)
    if not folder.is_dir():
        folder = BUILT_IN / target if (BUILT_IN / target / "scene.js").is_file() else MINE / target
    if (BUILT_IN / target / "vivarium.json").is_file() and target in ORDER:
        _, bad = read(BUILT_IN / target, True)
        return ["NO  " + b for b in bad] or [f"OK  {target} is built in, its vivarium.json is right"], not bad
    if not folder.is_dir():
        return [f"NO  there is no folder {target}, and none of that name in {MINE}"], False
    w, bad = read(folder if folder.is_symlink() else folder.resolve())
    if bad:
        return ["NO  " + b for b in bad], False
    lines = [f"OK  vivarium.json: {w['name']}, {len(w['settings'])} settings, {len(w['looks'])} looks"]
    code = (folder / "scene.js").read_text(errors="replace")
    unused = [s["id"] for s in w["settings"] if s["id"] not in code]
    if unused:
        lines.append("NO  scene.js never looks at these settings, so they would do nothing: " + ", ".join(unused))
    if "takeover" in w["uses"] and "takeover" not in code:
        lines.append('NO  "uses" says takeover, but scene.js never looks at w.takeover')
    if w["sees"] != "picture" and re.search(r"draw\.(screen|wipe)\b", code):
        lines.append('NO  scene.js uses draw.screen or draw.wipe, so "sees" has to be "picture"')
    if w["sees"] == "nothing" and re.search(r"\bw\.(words|windows|videos)\b", code):
        lines.append('NO  scene.js looks at w.words, w.windows or w.videos, so "sees" has to be "shapes"')
    if not CHECKER.is_file():
        return lines + ["NO  it cannot be run here: box/build.sh has not been run"], False
    values = {s["id"]: s["default"] for s in w["settings"]}
    if look:
        found = next((k for k in w["looks"] if k["name"].lower() == look.lower()), None)
        if not found:
            return lines + [f'NO  there is no look "{look}"'], False
        values.update(found["set"])
    by_id = {s["id"]: s for s in w["settings"]}
    for item in sets:
        key, _, raw = item.partition("=")
        v = fit(by_id[key], read_value(by_id[key], raw)) if key in by_id else None
        if v is None:
            return lines + [f'NO  "{item}" does not fit a setting of this vivarium'], False
        values[key] = v
    with tempfile.TemporaryDirectory() as tmp:
        shot = Path(tmp) / "desk.ppm"
        wins, words = desk(*size, shot)
        sees = w["sees"]
        boxes = [dict(zip("xywh", q)) for q in wins]

        def run(values, play, seconds, out=None):
            facts = world(w, values, *size, words=words if sees != "nothing" else [], windows=boxes if sees != "nothing" else [],
                          overDesktop=w["start"] == "quiet")
            path = Path(tmp) / "world.json"
            path.write_text(json.dumps(facts))
            cmd = [str(CHECKER), str(folder.resolve()), "--world", str(path), "--seconds", str(seconds), "--speed", str(speed)]
            # the picture is laid over the desktop; only one that may look is given it
            if sees == "picture" or w["start"] == "quiet":
                cmd += ["--shot" if sees == "picture" else "--behind", str(shot)]
            cmd += (["--play"] if play else []) + (["--out", str(out)] if out else [])
            try:
                got = subprocess.run(cmd, capture_output=True, text=True, timeout=max(60, seconds * 2))
                return json.loads(got.stdout.strip().splitlines()[-1])
            except subprocess.TimeoutExpired:
                return {"ok": False, "problem": "it is far too slow: it did not finish"}
            except (ValueError, IndexError):
                return {"ok": False, "problem": "it crashed the checker: " + (got.stderr.strip()[-200:] or "no reason given")}

        plays = "play" in w["uses"]
        runs = [("left alone", values, False)] + ([("played", values, True)] if plays else [])
        slowest = 0
        for name, v, p in runs:
            r = run(v, p, seconds, picture if picture and p == bool(play) else None)
            for line in r.get("log", [])[:10]:
                lines.append(f"    log: {line}")
            if not r["ok"]:
                lines.append(f"NO  {name}: {r['problem']}")
                continue
            slowest = max(slowest, r["average"])
            lines.append(f"OK  {name} for {seconds:g} s: {r['average']:.1f} ms a picture, {r['worst']:.1f} at worst")
            if r["drawn"] == 0:
                lines.append(f"NO  {name}: it drew nothing at all")
        # every end of every setting, briefly
        failed = []
        for s in w["settings"]:
            ends = {"switch": [not s["default"]], "slider": [s.get("min"), s.get("max")], "colour": ["#ffffff"], "text": ["", "W" * s.get("longest", 40)],
                    "choice": [o["value"] for o in s.get("options", [])], "many": [values_of(s)[:max(1, s.get("least", 0))] if s["type"] == "many" else []]}[s["type"]]
            for end in ends:
                r = run({**values, s["id"]: end}, plays, 2)
                if not r["ok"]:
                    failed.append(f"NO  with {s['name']} at {json.dumps(end)}: {r['problem']}")
        for k in w["looks"]:
            r = run({**{s["id"]: s["default"] for s in w["settings"]}, **k["set"]}, plays, 2)
            if not r["ok"]:
                failed.append(f'NO  with the look "{k["name"]}": {r["problem"]}')
        lines += failed or ([f"OK  every setting at its ends, and every look"] if w["settings"] else [])
        if slowest > 8:
            lines.append(f"NO  {slowest:.0f} ms a picture is too slow: keep it under 8, so it runs smoothly on battery")
        if picture and Path(picture).is_file():
            lines.append(f"    picture: {picture}")
        if "preview" not in w:
            lines.append("    no preview.jpg yet: the applet shows a plain tile until there is one")
    return lines, not any(line.startswith("NO") for line in lines)
