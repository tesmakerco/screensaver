# shell/shaders/ — scene shaders

GLSL shaders for Qt Quick. Each `.frag` (and Burrow's two `.vert`) has a compiled `.qsb` next to
it, which is what the QML loads. After editing a `.frag`, rebuild it (from this
folder):

```
/usr/lib/qt6/bin/qsb --qt6 -o frost.frag.qsb frost.frag
/usr/lib/qt6/bin/qsb --qt6 -b -o dirt.vert.qsb dirt.vert      # .vert files need -b
```

| Shader | Used by | What it draws |
|---|---|---|
| `frost.frag` | `Snow.qml` | The screen turning to snow: frosts letters/icons where snow landed, packs them, and paints out sections that gave way, using the full capture, the painted-out copy and a per-cell state texture. Transparent where nothing changed yet. |
| `snow.frag` | `Snow.qml` | The ground pile: a white layer of even thickness along the surface, then one fixed shade per screen height (lighter high, dark low), so settled snow keeps its shade. |
| `wash.frag` | `Wet.qml` | Rain on the screen: ink thinning where soaked, sections running off, beads of water that bend and catch light. |
| `water.frag` | `Wet.qml` | The rising tank water. |
| `dirt.vert`, `dirt.frag` | `Burrow.qml` | Earth, stone, tunnels and bulges, from the cell map the Rust core fills. Nothing is drawn where the desktop is untouched. |
| `tucked.vert`, `tucked.frag` | `Burrow.qml` | Worms' shadows behind the edge of the dirt, seen only through what has been dug. |

`dirt.frag` takes `closed` instead of `veil`: it is 1 once the worms have covered the
whole desktop, and 0 until then. Only if the core has failed does it follow the veil,
and then it makes earth of anything still left. The Burrow shaders are loaded by the C++ module (`../../burrow/qml`), and
all four `.qsb` files must be there or the scene gives way to snow.

`wash.frag` and `frost.frag` also take `veil` (0 to 1) and `fog`: late in a run
they swap the whole screen for the coarse copy so no text stays readable.

Full notes: `../../docs/how-it-works.md`.
