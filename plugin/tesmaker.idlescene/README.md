# plugin/tesmaker.idlescene/ — Idle Scene bar applet

`~/.config/omarchy/plugins/tesmaker.idlescene` is a symlink to this folder, and
`tesmaker.idlescene` is listed in the right bar section of
`~/.config/omarchy/shell.json`. Full notes: `../../docs/how-it-works.md`.

- `manifest.json` — Omarchy bar-widget manifest.
- `Panel.qml` — the applet. The scenes and their icons come from
  `scenesaver status` (snow and rain are built in for an older launcher).

Controls:

- **Left click:** open the panel. **Plugged in** and **On battery** each have
  what comes up, **Starts after**, **Locks after**, **Screen off after** and **Lock
  screen stays lit**; battery also has **Sleeps after locking**. A line at the top says, counted from the last touch,
  what they add up to. Below, the same for battery and plugged in: play on or stop at the lock time,
  **Speed**, **Turns interactive**, and **Start now**.
- **Right click:** plugged in, switch between nothing and what was picked.
- **Middle click:** start the scene now, picking it by season (interactive at once). The panel's **Start now** button uses the scene chosen in the panel.

Settings are written to `~/.config/scenesaver/config.json` through
`scenesaver set`. Reload after editing: `omarchy restart shell`.
