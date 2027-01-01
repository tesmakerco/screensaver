# plugin/tesmaker.idlescene/ — the Desktoporama bar applet

`~/.config/omarchy/plugins/tesmaker.idlescene` is a symlink to this folder, and
`tesmaker.idlescene` is listed in the right bar section of
`~/.config/omarchy/shell.json`. Full notes: `../../docs/how-it-works.md`.

- `manifest.json` — Omarchy bar-widget manifest.
- `Panel.qml` — the applet: two pages, and a page for each vivarium. Everything about them comes from
  `scenesaver status`, so a new one needs no change here.

Controls:

- **Left click:** open the panel, on one of two pages.
  - **When I'm away:** **Plugged in** and **On battery** each have what comes up, when, and when the
    password, the dark screen and (on battery) sleep follow. The box at the top adds the times up, counted
    from the last touch. Below, for both: **Leave films alone** and **Keep playing until I'm back**.
  - **Vivariums:** all of them. Each has its own page with **Try it now**, **How to play**, its looks and its
    settings. How fast they take over and when you can play is set here for all, and can differ on a page.
    Under **Make your own** are the guide and a line to give an agent.
- **Right click:** plugged in, switch between nothing and what was picked.
- **Middle click:** start one now, picked by season (interactive at once).

Settings are written to `~/.config/scenesaver/config.json` through
`scenesaver set`, `tune` and `look`. Reload after editing: `omarchy restart shell`.
