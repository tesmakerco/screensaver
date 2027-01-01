# How it works

For changing the code. To install and play, see the [README](../README.md).

## Architecture

1. **Idle trigger.** `plugin/tesmaker.idle/Service.qml` (the
   Omarchy idle service) calls `scenesaver idle-start` when the screensaver
   time comes. That returns 0 if the scene took over or nothing is to come up, 1 if
   the stock screensaver should run (picked in the applet) or the session is already
   locked.
   Its lock timer calls `scenesaver lock-due` first; if the scene is running it
   takes the lock over (drops a `lock-due` file in `$XDG_RUNTIME_DIR/scenesaver`)
   and the command stays until the lock has happened (see *If the scene crashes*).
   Its screen-off timer calls `scenesaver screen-off`. That timer runs on past a
   lock; only input or stay-awake ends it.
   A second idle monitor there ignores "keep awake" holds, so it knows whether
   anybody is there. When it goes idle on its own it calls `scenesaver video-start`
   (see *A video playing*).
2. **Timing.** `bin/scenesaver-power` (`scenesaver-power.service`, user
   unit) runs `scenesaver timeouts` when the config or the power changes, and writes
   the times that count now into the `idle` block of `~/.config/omarchy/shell.json`.
   It also suspends, on battery only, `batterySleep` minutes after a lock.
3. **Launcher.** `bin/scenesaver` captures each screen with `grim`, finds
   what stands out on it (sections) and plans platforms, writes
   `$XDG_RUNTIME_DIR/scenesaver/scene.json` plus the captures, and runs
   `qs -p shell`. Captures are mode-0700 and deleted when the scene ends
   (kept with `SCENESAVER_KEEP=1`).
4. **Scene.** `shell/shell.qml` opens one overlay per screen, handles leaving
   and locking, and loads the vivarium's QML file. Snow, Rain and Worms have one each; Ants
   and made ones share `Box.qml`, which runs their `scene.js` in `box/`.
5. **Applet.** `tesmaker.idlescene` in `~/.config/omarchy/shell.json` (right bar
   section).

## Settings

`~/.config/scenesaver/config.json`, written by the applet or
`scenesaver set KEY VALUE`:

| Key | Meaning |
|---|---|
| `pluggedShow`, `batteryShow` | What comes up: `auto` (snow in Dec, Jan, Feb; rain otherwise), `shuffle`, `snow`, `wet` (shown as Rain), `burrow` (shown as Worms), `ants`, the id of one of your own, `wallpaper` (the desktop's own, dismissed by any movement), `stock` (the old text screensaver) or `none`. |
| `pluggedStart`, `batteryStart` | Minutes without input before it does. |
| `pluggedLock`, `batteryLock` | Minutes without input before the session locks, 0 for never. |
| `pluggedOff`, `batteryOff` | Minutes without input before every screen goes off, 0 for never. A scene still up ends, and locks if the lock was waiting for it. |
| `pluggedLit`, `batteryLit` | Seconds the lock screen stays on after a lock or a key there, 0 for always. |
| `batterySleep` | Minutes from the lock to suspend, on battery, 0 for never. |
| `lockWaits` | true: a scene that is up at the lock time plays on and locks when somebody leaves it. false: it gives way to the lock screen. |
| `overVideo` | false: no scene starts while a video plays. true: plugged in, it starts round a video in a window, if that video holds the screen awake (browsers do, Plex does not). See *A video playing*. |
| `interactiveMinutes` | Minutes after the start before characters appear and input stops dismissing it. |
| `speed` | 0.25 to 16; 1 fills the screen in about 20 minutes, 16 in about 75 s (snow and rain; Burrow takes as long as its worms do, see there). Above 4 the rain and snow also fall visibly faster. It never changes how fast fish, snowballs, snowmen or worms move, grow or play. The top is meant to feel too fast. |
| `vivariums` | What was picked on each one's own page, by id, written by `scenesaver tune` and `look`. Only what differs from its defaults is kept. |

A config from before 2026-12-28 (`enabled`, `scene`, `startMinutes`, `lockMinutes`) is
read as the plugged-in choice and start time; the first change writes the new keys.
`lockMinutes` 0 becomes `lockWaits` true. Any other value, or none (it was 60 then), becomes
false: the scene then locks at the lock time, not that long after its own start.
With `lockWaits` on, a scene that is up at the lock
time stays, unlocked, until someone leaves it. The screens going off after the lock time
also ends it and locks. Going off before the lock time only ends the scene; the session
then locks at the lock time, in the dark. With `lockWaits` off, the scene locks by itself
at the lock time, and `lock-due` locks if it has not after 15 s.

This repo keeps the settings and works out the times (`scenesaver timeouts`). What acts on
them is `scenesaver-power` and `tesmaker.idle` (start, lock, screen off, sleep). How long the lock screen
stays lit needs a lock screen that reads it, which is not in this repo.

**Screen off and the lock.** Hyprland 0.57.2 takes a lock while every screen is off
(`SessionLockManager.cpp`), so either order works. What does cause trouble is a monitor
shared with another computer: it switches to the other one when this one goes dark.
On battery an app that asks to stay awake is obeyed: no screensaver, lock or screen off
until it lets go. Plugged in, only a video or a full-screen window is.

Other commands: `scenesaver status`, `scenesaver get`,
`scenesaver start [auto|shuffle|ID|wallpaper]`, `scenesaver stop`, and `tune`, `look`, `new` and
`check` (see `../bin/README.md`).

## How a run goes

1. Idle for the start time: the scene starts, sparse at first.
2. Until `interactiveMinutes` later, any key, click, or mouse travel ends it.
3. After that it is interactive: the player characters appear. Esc, Q (not in
   Burrow), or the Leave pill ends it.
4. Lock: once the normal lock time has passed, leaving the scene goes to the
   lock screen (with `lockWaits` off the scene ends there and then).
5. Screen off: at that time the screens go dark and the scene ends.

Started from the applet (**Try it now**), middle-clicking the applet (which uses the season scene), or
`scenesaver start [snow|wet|burrow]`, it is interactive at once.

## A video playing

While a video plays on a screen nothing starts, locks or goes dark (`scenesaver watching`,
asked by `tesmaker.idle` before each idle begins, again when the lock or
screen-off time comes, and every 15 s while one plays). When it ends, the
idle times count from there. With `overVideo` on and the machine plugged in, the scene
starts round a video that is in a window; the rest of this section is about that. Only
`video-start` does that, and `tesmaker.idle` calls it only when something holds the screen
awake. So a player that never does (Plex) is always left alone, `overVideo` or not.

A playing video keeps the normal idle timer from firing. `tesmaker.idle/Service.qml`
has a second idle monitor that ignores that hold and runs `scenesaver video-start`
after the same wait. If a video plays in a window, `overVideo` is on, the machine is plugged in and a scene
is picked for that, the scene starts and leaves the window clear. When something else
holds the screen awake it starts nothing and exits with 3, and the idle service then goes
through its normal times as if there were no hold (*What counts as a video*, below).

- **Part-screen video** (window covers 80% or less of its screen): the scene
  starts on every screen and leaves the **whole video window** clear (`holes` in
  `scene.json`; `shell.qml` masks the scene away over it). Snow piles along the
  window's top edge and snowballs can stand there; in rain the window is a solid
  block fish swim round.
- **Full-screen video, or a window covering more than 80% of its screen:**
  nothing starts.
- **Video ends, pauses, moves, closes or goes full screen:** after 12 s
  (`VIDEO_SETTLE`) the scene stops and, unless the video is now full screen,
  starts again from a fresh capture without the gap. Normal idle and lock
  timing applies from there.
- While the video plays, nothing locks and the screens stay on.
- Pressing **Try it now** in the applet while a video plays also leaves that window
  clear.

**What counts as a video (2026-12-24, `is_video`):** holding the screen awake is
not enough. The Claude app does it while it works, and its window was left clear.
Browsers and players (`PLAYERS`) count on the hold alone, sound off or not; any
other app must also have a sound stream running (`pactl`), and if that cannot be read it does not count. Not holding it does not rule a
video out either: Plex never does (2026-12-28, the scene covered a film). So a video
player's window (`VIDEO_PLAYERS`) also counts while it has sound running. A paused one has none. A full-screen window
that holds the screen awake always stops the scene from starting (it may be a
game). When something holds the screen awake but no video plays, `video-start`
exits with 3 and the idle service runs its normal idle times. The launcher counts
the lock time itself as well (`lock_delay`) for every idle start, so leaving after
the lock time locks even if someone played in the scene meanwhile.

This was built and tested only with a pretend video window; real detection and
the idle trigger were not confirmed with a real video.

## The veil: nothing stays readable

The weather only changes what it lands on, so on its own each scene always left
some text: the top bar (never made a section), writing too faint for
`find_sections`, and anything that appeared on the live screen after the capture.
Since 2026-12-24 `shell.qml` has a `veil` value that goes from 0 to 1 between 10
and 20 scene minutes divided by `speed` (2.5 to 5 minutes at speed 4). Both
`wash.frag` and `frost.frag` use it to swap the whole screen, in growing patches,
for `<output>.fog.ppm`: the painted-out copy averaged over 48 px blocks. At 1 the
scene is opaque and no text is left. Only a playing video's window stays clear.
A new scene must honour `app.veil` too. Burrow is the exception, on purpose: its worms clear the desktop themselves, and the veil only steps in
if its core fails.

Checked off screen with a made-up desktop (headless `gamescope`, both scenes, old
and new, contrast stretched); not yet seen on the real screens.

## Cost and the quiet start (2026-12-24)

Both scenes were rebuilt to be lighter and to begin almost unnoticed. Where this
disagrees with the two model sections below, this is right.

- **Start:** a flake or drop or two at first, growing to the full storm after
  240/sqrt(speed) s in snow (120 s at speed 4, 480/speed s above that) and 90 s at speed 4 in rain. Both
  scenes read the capture to find where writing really is, so flakes rest on the
  tops of letters and window edges, and beads catch on letters. In snow nothing
  gives way during the first half of that time; then sections crumble, bottom first.
- **Cost** at 3440x1440, 100 fps throughout, % of one core / GPU %. Before: snow
  8/7 at the start and 48/15 late, rain 13/10 and 61/17. After: snow 3/2 and
  22/5, rain 5/6 and 33/10. The savings came from drawing: flakes ride in 40 moving
  bands, raindrops carry their transparency in the colour (per-item `opacity` stops
  Qt batching them), canvases are small or cropped, and the wash is drawn once into
  a kept picture instead of twice a frame.
- Checked only off screen on a made-up desktop, much of it in fast-forward. Not yet
  seen on the real screens, with a real video, or over a whole night.
- Less text is cleared by the weather itself than before; the veil takes the rest.

## Snow model

At start the launcher captures each screen and plans a level from it
(`find_sections`, `plan_level` in `bin/scenesaver`):

- **Sections**: whatever stands out from the screen's usual tone (words, lines of
  text, icons, light panels), boxed on a 4 px grid. It also writes a copy of the
  screen with the sections painted out (`<output>.plain.ppm`).
- **Platforms**: one section per slot, tier by tier from the bottom (tiers 96 px
  apart, slots offset on alternate tiers), the widest there; a slot with no
  section falls back to its strongest edge.

Flakes fall at two depths and either can land on a section (the nearer ones
mostly sail past to the ground pile). Nothing on screen changes except where a
flake or falling snow lands: the flake slows and melts into the dab of snow it
leaves, about its own size, right where it hit. Thin snow shows only on what it
can cling to: first it frosts the letters under it (they turn to snow and
swell), and only a deep patch covers the bare space between them. Once a section
has taken its fill it either stays (a platform, packed solid) or, after a few
seconds, gives way: it comes down as a shower of loose snow onto the sections
below and is replaced by the painted-out backdrop, so what was written there is
gone. The screen opens to this from the bottom: a quarter, half, three
quarters, all. `shaders/frost.frag` draws this from the full capture, the
painted-out copy, and a per-cell state texture; it is transparent wherever
nothing has changed yet.

The ground pile only changes where something lands. A flake comes to rest in the
nearest hollow, so falling snow lies smooth; heavier falls roll only off a real
slope, so they build mounds. When a slope gets steeper than `steep` (over four
columns) it lets go all at once and slides until nothing is steeper than
`rest` (both in `shell/Snow.qml`).

The pile is shaded by `shaders/snow.frag`: a white layer of one thickness along
the surface, and under it one shade per height on the screen (lighter up high,
dark at the bottom), so settled snow keeps its shade while more piles on.

Pines sprout on the pile and stay where they rooted. Their boughs catch the
flakes that would have landed under them; the load shows on the boughs and comes
off in one go around the tree when it gets too heavy, in a gust, or when a
character brushes the trunk. The snow rises around them until they are buried,
and new ones come up elsewhere later.

Each flake adds its own area times one ratio fixed per run (logged as "each
flake piles N x its own area").

Characters (interactive phase): snowballs pop out of the pile, roll and jump
between platforms after crystals, and flee snowmen. At enough mass a ball turns
into a snowman; at full size it climbs, plants a flag and bursts into crystals.
Jump reach was set from the captured levels: with the old jumps a big snowman
could reach 0 to 17% of the platforms on most of them, now (jump plus air hop)
76 to 100%. Growth and movement do not follow `speed`. Controls are under *How to
play*.

## Rain model

Same plan as snow (sections, platforms, capture, painted-out copy), except that
for rain the launcher finds sections by colour distance from the screen's usual
colour (limit 26) so coloured and faint writing counts too. Drawn by
`shaders/wash.frag` and `shaders/water.frag`.

- Above the water a raindrop that hits a section leaves a bead of water there
  (it bends what is under it and catches the light, then dries) and a bead that
  trickles down through the writing and drips off the bottom edge. Ink thins
  only where water has been. A soaked section runs off: short ones fade, tall
  ones go from the top down with a ragged edge. Broad patches of colour only
  look wet until they go as a whole.
- What is washed off sinks as silt and settles where it lands, so the sand
  floor (low dunes to start with) builds up under the busiest parts of the
  screen, about 46 px on average once everything has gone.
- The water rises a little per drop that reaches it; the amount is kept such
  that half the screen takes about 20 minutes at speed 1, whatever the screen's
  content catches. It stops at 56% of the height.
- What the water reaches becomes the tank. Platform sections turn into rock
  ledges with coral, which are solid: fish go round them, crabs walk them, eggs
  are laid on them, weed and some kelp grow on them, small fish and the pike
  hide under them. Other writing dissolves into silt, and some of it seeds kelp
  on the floor below.
- Player goal: `openShell` at `fullLen`, `leavePearl`, young (`own`), dots (`pip`).
- Tank rules: hunters (once 34 px long) and pike eat fish that fit their mouth.
  Minnows school, and a charge into a school mostly misses. Puffers are
  poisonous: the eater sickens, shrinks, can be eaten by smaller fish for 14 s,
  and avoids those colours for good. Mimics wear the same colours, harmless.
  Small fish hide in kelp and under ledges. Pike wait in cover and lunge. Fed
  fish lay eggs on ledges; minnows and young hunters eat other kinds' eggs. The
  dead sink onto a ledge or the floor and crabs fetch them. Kinds that run
  short swim in from the sides; a bigger tank holds more.
- Test log line: `rain t=… water=… washed=… rock=… sand=avg/max kelp=… weed=…
  plankton=… eggs=… fish m/h/p/mi/pk/c=… players=… dead=… eaten=… poisoned=…
  lunges=…`.

## Made vivariums and the box

A vivarium is a folder with a `vivarium.json`: what it is, its settings, looks and how to play
(`bin/vivariums.py` reads and checks it; guide: `vivariums/README.md`). The built-in ones are in
`vivariums/`, your own in `~/.local/share/scenesaver/vivariums`. Settings stay when one is removed
for a while. One that cannot be read is left out and named in `status` under `broken`.

Ants and made ones also have a `scene.js`. It runs in the box (`box/`): a JavaScript engine with no
programs or internet. The box reads `scene.js` and the pictures beside it (never through a link),
and what the script saved. The script gets at no other files. Of the desktop it is given only what
`sees` asks for. There is a limit on time, on what it draws, and on its pictures and what it saves.
The memory of its own variables has no limit. One that hangs or breaks is stopped and snow takes
over; locking is the shell's and the launcher's business and goes on as always. The box is in the
screensaver's own process, so it is no reason to trust a stranger's script.

Inside `box/` the code still says wallpaper (`WallpaperBox`, `wallpaper-check`).

## Worms model (`burrow`)

Worms take over the desktop from underneath, slowly, and then go on forever.
Three of the earlier game's guns, its digging and its swing rope. No rounds, score, sound or shake; blasts light
up only the ground around them.

**Parts.** All rules live in Rust, `burrow/core` (no dependencies). A small C++
QML module, `burrow/qml`, owns that world and hands Qt its cell map (one texel per
2 px cell: solid, turned to earth, hardness) and its triangles. `shell/Burrow.qml`
passes time and input on and draws with `shaders/dirt.frag` and
`shaders/tucked.frag`. If the module, a shader or the world fails, `shell.qml`
swaps to snow.

**Speed** moves only when worms turn up and how soon they get keen on the desktop.
Walking, digging, ropes, guns and healing run in real time at every speed.

**Timeline**, minutes:seconds at speed 4 (other speeds scale it):

| Time | What happens |
|---|---|
| 0:00-0:15 | Now and then a crumb drops off a contrasty edge. |
| 0:15-0:45 | One low bulge creeps along under an edge. |
| 0:45-1:30 | Two eyes look out, then one small worm nibbles. |
| 1:30-2:00 | Two to four worms, a chunk comes loose, the first slow swing. |
| 2:00 | Worms go their own way, swinging from text and window edges. From 2:04 a shot or a lump of dirt now and then; the first grenade is a small one. |
| 2:00-9:20 | They get keener. |
| until it is gone | Minutes, not seconds: see below. Then the arena, opaque, without end. |

**Contrast makes the world** (`contrast.rs`). It reads the capture once. Whatever
stands out from its surroundings, be it wallpaper, a photo, a window edge, an icon
or text, first holds the worms up and later becomes stone; plain areas become soft
soil. A stone too small to notice is left out, as in the earlier game. Hardness is smoothed into lumps bigger than letters with noisy
outlines, so neither colour nor shape can be read once it is earth. Earth
takes the desktop's own colours, heavily blurred.

**The takeover is only what worms do.** Nothing fades or creeps in by a clock, and with no
worms about nothing changes (a test holds that). Text and whatever else stands out is
solid until something hits it; plain desktop is open air. Shots and digging take out what
stands out and leave the painted-out desktop (`crater`, `dig`; `paper` in `world.cpp`
paints it), and thrown dirt is earth at once (`lump`), with a rim of 2 cells and no more. Worms go for whatever is left (`prey` in `ai.rs`), the last bits
included, and fill the open space with dirt. When under 6% is still desktop, those scraps
close over (`LAST` in `heal.rs`); then the capture is dropped (`bw_covered`).

How long that takes, simulated at speed 16 with nobody playing: half of all writing is
gone after 2 to 4 minutes, nine tenths after 5 to 7 minutes on a small screen and 11 on an
ultrawide, the last of it after 12 to 38, and all of the desktop after 19 to 43. Until the worms have covered it, anyone
near the screen can read what is left; with `lockWaits` on nothing else hides it
either, since the session only locks when somebody leaves the scene or the screens go off. `lab clear`
measures how long it takes.

**How it comes back.** Worms do most of it (`shoot` in `ai.rs`): from about 24% open
space they start shooting dirt back in, and the emptier it is the more they shoot. When
it closes up they blast and dig instead. Narrow tunnels left alone for 20 to 40 s
still close from their walls, never onto a worm, a rope's hold or a round; big holes
only do so above 32%, as a backstop (over a video, where nobody shoots once the
desktop is covered, that is what holds it). When too little is open, soft ground gives way, near the worms first. Stone grows back slowly toward the original contrast map, with drift. Simulated,
the arena stays between 25 and 31% open: mostly solid, like
the earlier game's maps.

**Play comes from an earlier worms game** (`worms.rs`, `rope.rs`, `guns.rs`). Walking, jumping, the
rope, magazines, damage and loading use its numbers, scaled by 1.7 (its pixels to ours)
and from its 45 ticks a second to seconds. A test swings the rope beside the earlier game's own
sums, tick by tick. Walking into soil still digs, as it always did here.

**Colour** (`bits.rs`). A blast burns from near white through
one of six colours (gold, violet, cyan, lime, pink, amber), all of it faded (`mute`) to
sit with the ground's own colours. Lumps and drops of a
beaten worm rest for some seconds, then fade with their stains. None of that shows
until much of the desktop is earth, unless somebody plays: before that a blast is dust and crumbs, so
the start stays quiet. The blood's red is mixed into the
ground's own colour (`red`), so it is only noticed on a second look, a little more
clearly while somebody plays.

**Eyes** (`gaze` in `bits.rs`) stay behind for half a minute or so. They stare after
worms, blink and wink out of step, hop over to their other half, jump when somebody
comes too close, and nod off. A dozen at most.

**The player** (`play.rs`). The first input takes over a worm, drops whatever rope the
computer had it on, and marks it with a puff and a longer scarf. It digs out near the
pointer if it was far away. The same happens on coming back after 20 s. A jump
asked for a moment early, or a step past the edge, still counts. Computer worms then
fight (`duel` in `ai.rs`): about 14 beaten worms in 90 s, against about 6 with nobody
playing.

**Over a video**, with nobody joined, computer worms throw only dirt, from scene time
2:04 until the desktop around the video is covered, and shoot nothing after that. The
window is solid ground they can walk on.

**Test log line** (`SCENESAVER_TEST=1`): `burrow T=... desktop=...% open=...% healed=...
worms=... kills=... grenades=... clods=... piled=... ropes=... stuck=... players=... at x,y ...`.

### Building it

```
burrow/build.sh                                  # needs cmake, a C++ compiler, cargo, Qt headers
cd burrow/core && cargo test --release --offline # the rules
cargo run --release --offline --example lab -- soak 3440 1440 6 1   # 6 simulated hours
cargo run --release --offline --example lab -- fight 1 play         # 90 s with a stand-in player
cargo run --release --offline --example lab -- clear 3440 1440 16 1  # how long the desktop lasts
cargo run --release --offline --example lab -- eyes /tmp/eyes 3      # close-ups of the eyes left behind
```

`build.sh` downloads nothing and puts the module in `burrow/import/Burrow`, which
is not kept in git: build it once after cloning. `burrow/build` and
`burrow/core/target` are not either. `box/build.sh` does the same for the box, into `box/import/Wallbox`
and `box/bin`. Rebuild after a Qt upgrade if the scene falls back to
snow. The guns and the new colours have only been checked in an invisible
compositor, with OpenGL, and by a stand-in player.

## If the scene crashes

The launcher sets `QS_DISABLE_CRASH_HANDLER=1`. With Quickshell's own handler a
crash could start the scene again under a process that never ended; the launcher
then thought a scene was running and swallowed the idle lock. Now a crash ends it.

When a scene ends by itself, for whatever reason, and the lock deadline had passed
(`lock-due`), the launcher checks that the session is locked and locks it if not.
That also covers a failed lock command (it tries again and looks that it took),
leaving just as the deadline passes, `scenesaver stop`, and a video going full screen.

The launcher can be killed or freeze too, so something else watches it (`guard` in
`bin/scenesaver`). `scenesaver lock-due` does not return at the deadline: it waits
until the session has been locked, and locks at once if the launcher is gone, after
15 s if only the scene is gone, and after about 40 s if the scene runs but no longer
answers `qs ipc` (three misses). Then it ends whatever was stuck. If that command is
itself killed, `tesmaker.idle/Service.qml` sees it fail and locks. The launcher counts the
lock time as well for every idle start with no video window (playing in the scene ends the
idle service's own count), and starts its own guard when that comes. With a video window
left clear nothing is counted until the video ends and the scene starts again.
`tests/lock/run.sh` plays all of this through off screen, with stand-ins for the
desktop and the lock command; it never locks the real session.

## Known follow-ups and caveats

- **Same lock path (checked 2026-12-24):** all scenes share all of it. Leaving
  goes to the lock screen only after the idle lock time.
- **Screen off (2026-12-28):** tested off screen with stand-ins. Real screens going
  off and coming back, and the two idle monitors together, were not.
- **Video cutout** has only been tested with a pretend video window. Not
  confirmed: detection of a real playing video, the second idle monitor firing
  from a real idle, and the normal idle timer taking over after a video ends.
  The restart when a video ends loses the snow or water built up so far and
  shows the desktop for about a second. If YouTube autoplays the next video
  within 12 s, the scene carries on as if nothing changed. A paused video looks
  like an ended one, so the scene covers it. Music from
  an app that is not a browser or player, with no window playing it on screen, is no video,
  so the normal idle times run and the scene covers the whole screen. Theatre mode or resizing
  mid-video leaves the gap wrong until the next 3 s check.
- **Blinking flake (snow):** a blinking flake was seen in the top right of both
  screens in snow. It was not reproduced in click-through test mode and is still
  unexplained.
- **Rain stain:** washed text leaves a faint blurred stain where it stood, until
  the veil closes.
- **Start while locked:** starting a scene while the screen is locked takes
  about 20 s, apparently because the screen capture stalls. A normal start
  before the lock is unaffected.
- `shell/Plant.qml` is unused (older weed drawing); left in place.
- Snow slides came more often after the pines were added (mounds from shed
  snow). If too busy at normal speed, raise `steep` in `shell/Snow.qml`.

## Test without taking the keyboard

```
SCENESAVER_KEEP=1 scenesaver start snow; scenesaver stop    # leaves scene.json
SCENESAVER_DIR=$XDG_RUNTIME_DIR/scenesaver SCENESAVER_TEST=1 SCENESAVER_ONLY=HDMI-A-1 \
  SCENESAVER_WARP=60 SCENESAVER_DEMO=1 qs -p shell
```

`TEST` is click-through and never locks, `WARP` multiplies scene time, `DEMO`
scripts a pointer and keyboard players. Use `wet` or `burrow` instead of `snow` for the others. Run by hand like this,
`burrow` also needs `QML_IMPORT_PATH=$PWD/burrow/import`.
The real scene grabs the keyboard on every screen, so don't start it while
someone is working.

After editing a `.frag`: `/usr/lib/qt6/bin/qsb --qt6 -o X.frag.qsb X.frag`.

