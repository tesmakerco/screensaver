# bin/ — scenesaver launcher

`scenesaver` is the Python launcher. `~/.local/bin/scenesaver` is a symlink to
it. Full notes: `../docs/how-it-works.md`.

## Commands

| Command | What it does |
|---|---|
| `scenesaver start [auto\|shuffle\|snow\|wet\|burrow\|ants\|ID\|wallpaper]` | Start on every screen, interactive at once (play mode; the wallpaper never is). `--idle` starts in the dismissable phase. |
| `scenesaver stop` | End it. |
| `scenesaver idle-start` | Called by `tesmaker.idle/Service.qml`. Exit 0 if the scene took the idle, `none` is picked or a video is playing (nothing comes up), 1 if the stock screensaver should run (`stock` picked) or the session is already locked. |
| `scenesaver video-start` | Called by the second idle monitor while a video keeps the screen awake. Starts the scene round the video window if `overVideo` is on (exit 4, nothing, if not); exit 3 when the hold is not a video (Claude working), and the idle service then goes on as usual; also exit 4 for a full-screen window or a video covering more than 80% of its screen, on battery, when the session is locked, and when wallpaper, stock or none is picked while a video plays. |
| `scenesaver watching` | Exit 0 while a video plays on a screen, the session is not locked and no scene covers it, else 1. |
| `scenesaver lock-due` | Called by the idle lock timer. Exit 1 at once if no scene runs. Otherwise it stays until the session has been locked, and locks if the scene is killed or hangs, or is still up after 15 s with `lockWaits` off; exit 0 when that worked. |
| `scenesaver screen-off` | Called by the screen-off timer. Turns every screen off and ends the scene, which locks if the lock was already due. Before that the idle lock follows at its own time. |
| `scenesaver timeouts` | Seconds for screensaver, lock, screen off and sleep, plugged in and on battery (JSON). Read by `scenesaver-power`. |
| `scenesaver status` / `get` | JSON state / settings. |
| `scenesaver set KEY VALUE` | Change `~/.config/scenesaver/config.json` (keys in `../docs/how-it-works.md`, *Settings*). |
| `scenesaver tune ID [KEY [VALUE]]` | One vivarium's own settings: set one, put one back (no value), or put all back (no key). `speed` and `interactiveMinutes` work here too, for that one only. |
| `scenesaver look ID [NAME]` | Give it one of its looks; no name puts everything back. |
| `scenesaver new NAME` | Make a folder for a vivarium of your own, and print where it is. |
| `scenesaver check FOLDER\|ID` | Read and run one without a screen, and say what is wrong. Options: `--seconds`, `--speed`, `--play`, `--picture FILE`, `--look NAME`, `--set KEY=VALUE`. |

`vivariums.py` reads and checks every `vivarium.json`; the guide is `../vivariums/README.md`.

## What a start does

1. Picks the vivarium (`auto` = snow in Dec/Jan/Feb, rain otherwise; `shuffle` = any).
   `SCENES` at the top comes from the folders in `../vivariums` and
   `~/.local/share/scenesaver/vivariums`. If those cannot be read there is still Snow.
2. `grim` captures each screen; `find_sections` boxes what stands out (by
   brightness for snow, by colour distance, limit 26, for rain) and writes a
   painted-out copy `<output>.plain.ppm` and an unreadably coarse one,
   `<output>.fog.ppm`, for the veil.
3. `plan_level` picks platform sections tier by tier.
4. `video_windows` finds visible windows playing a video (`is_video`); `carve`
   removes sections and edges inside them (their top edge becomes a platform in
   snow).
5. Writes `$XDG_RUNTIME_DIR/scenesaver/scene.json`, forks, runs `qs -p <project>/shell`
   with `burrow/import` and `box/import` on the QML import path and Quickshell's crash handler off.
6. While a video window is left clear, the child checks it every 3 s; once it
   has ended, moved, closed or gone full screen for `VIDEO_SETTLE` (12 s), the
   scene is restarted from a fresh capture. The pid file holds this child.
7. If the scene ended after the lock deadline, however it ended, and the session
   was not locked, locks it (see *If the scene crashes* in `../docs/how-it-works.md`).
8. Cleans up captures on exit unless `SCENESAVER_KEEP=1`.

`__pycache__/` is Python's bytecode cache and is not tracked.
