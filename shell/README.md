# shell/ — the scene (Quickshell)

Loaded by `qs -p shell` from `bin/scenesaver`, which passes the runtime folder
in `SCENESAVER_DIR`. Full notes: `../docs/how-it-works.md`.

Each vivarium is a module of its own in the shared framework, which owns the
universal triggers, settings, idle start with no mouse move, and playing-video
window avoidance. 

## Files

| File | Role |
|---|---|
| `shell.qml` | Entry point. One overlay window per screen (all screens, or `SCENESAVER_ONLY`). Handles the dismissable vs interactive phase, Esc / Q / Leave pill, locking (`lock-due` file, `lockWaits`, `omarchy-system-lock`), quitting if the session gets locked another way, and the mask that cuts the scene away over a video window (`holes` in `scene.json`). Keyboard players' keys are passed to the loaded scene's `key()`; mouse buttons to `pressButton()` / `releaseButton()` (0 left, 1 right) if it has them, else `press()` / `release()`. A scene that will not load or sets `failed` is replaced by snow. |
| `Snow.qml` | Snow scene: flakes, snow on sections, the ground pile and slides (`steep`, `rest`), pines, snowballs and snowmen, three players. |
| `Snowman.qml` | Draws a snowman from its base point. |
| `Wet.qml` | Rain / fish tank scene: rain washing sections, silt and sand, rising water, rock ledges with coral, fish AI, three players. |
| `Burrow.qml` | Worms scene: passes time and input to the world in `../burrow` and draws it. |
| `BurrowPanel.qml` | Worms: a thin strip on the bottom edge with the guns while somebody plays; its keys go after 15 s. |
| `Box.qml` | Every made vivarium, Ants too: passes time, input and what it may know of the desktop to the box in `../box`, which runs its `scene.js` and draws it. |
| `Wallpaper.qml` | The desktop's wallpaper as the screensaver, never interactive. |
| `Crystal.qml`, `Flag.qml` | Snow: the snowflake to eat, and what a full-grown snowman leaves. |
| `Shell.qml` | Rain: the shell a player leaves its pearl in. |
| `Fish.qml` | Draws one tank creature (minnow, hunter, puffer, mimic, pike, crab). |
| `Plant.qml` | **Unused** older weed drawing; nothing references it. |
| `shaders/` | See `shaders/README.md`. |

## Test mode (no keyboard grab, click-through, never locks)

```
SCENESAVER_KEEP=1 scenesaver start snow; scenesaver stop
SCENESAVER_DIR=$XDG_RUNTIME_DIR/scenesaver SCENESAVER_TEST=1 SCENESAVER_ONLY=HDMI-A-1 \
  SCENESAVER_WARP=60 SCENESAVER_DEMO=1 qs -p shell
```

## How to play

Up to three players once the scene is interactive. Keyboard players join on
their first key. Esc / Q leave (in Worms, Ants and made ones only Esc).

### Snow (`Snow.qml`)

- **Mouse — red cap:** your snowball heads for the pointer; **click** to jump.
- **WASD + Space — blue cap:** **A** / **D** run, **W** or **Space** jump,
  **S** drop through a platform.
- **Arrows + Enter — green cap:** **Left** / **Right** run, **Up** or **Enter**
  jump, **Down** drop through a platform.

How each game plays is in *How to play* in `../README.md`. Left alone a few
seconds, your character plays by itself.

### Rain / fish tank (`Wet.qml`)

- **Mouse — teal fish with a yellow fin:** swims toward the pointer; **click**
  for a burst of speed.
- **WASD + Space — pink fish:** **W A S D** swim, **Space** burst.
- **Arrows + Enter — green fish:** arrow keys swim, **Enter** burst.

Eat smaller fish. Minnows school and are hard to hit. Puffers are poisonous
(sick, shrink, edible by smaller fish for ~14 s). Mimics look like puffers but
are harmless. Pike wait in cover and lunge. Hide in kelp and under rock ledges;
eggs are laid on ledges. Eaten, you return after 3 s.

### Worms (`Burrow.qml`)

One player: **A D** walk, **W** jumps, digs up and reels the rope in, **S** digs and
lets it out, **Space** jumps, **E** digs,
**R** loads; the mouse aims, **left button** shoots, **right button** (or **Shift**) holds
the rope, **wheel**, **Q** or **1** to **3** change guns. `BurrowPanel.qml` shows the guns, and at
first the keys, in a thin strip on the bottom edge. The full table is in `../README.md`.
A scene that sets `usesQ` gets Q as a key; elsewhere Q leaves.

Beaten, you dig out again after 2.5 s. Left alone for 8 s, your worm plays by itself.
