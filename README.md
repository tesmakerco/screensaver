# Idle Scenes for Omarchy

A screensaver you can play, for the [Omarchy](https://github.com/basecamp/omarchy) desktop. Leave the
computer alone and snow piles up on your windows, rain washes the text away and fills a fish tank, or
worms dig up the whole desktop. After a while characters appear and up to three people can play.

![Snow piling up over a desktop](docs/snow.jpg)

| Rain and the fish tank | Worms |
|---|---|
| ![Rain](docs/rain.jpg) | ![Worms](docs/worms.jpg) |

(The pictures are from the standalone Idle Scenes app, which shares these scenes. That one needs no Omarchy.)

A small applet in the bar picks what comes up and when, when the computer locks, and when the screens go
off, plugged in and on battery.

## What it needs

Omarchy 4 (made and used on 4.0.6 with Hyprland; nothing else has been tried), `grim`, Python 3, and for the
worms Qt 6.5 or later with its headers, CMake, a C++ compiler and Rust. On Arch:

```
sudo pacman -S --needed base-devel cmake rust qt6-base qt6-declarative grim libpulse
```

## Install

From the folder you cloned this into:

```
burrow/build.sh                                   # the worms; without it that scene turns into snow
mkdir -p ~/.local/bin ~/.config/omarchy/plugins
ln -s "$PWD/bin/scenesaver" ~/.local/bin/scenesaver
ln -s "$PWD/plugin/tesmaker.idlescene" ~/.config/omarchy/plugins/
omarchy plugin enable tesmaker.idlescene right
```

Now **Start now** in the applet, or `scenesaver start snow` (or `wet`, `burrow`), starts a scene. Esc leaves.

**To have it come up by itself**, and to let the applet set the lock, screen-off and sleep times, also:

```
ln -s "$PWD/plugin/tesmaker.idle" ~/.config/omarchy/plugins/
ln -s "$PWD/bin/scenesaver-power" ~/.local/bin/scenesaver-power
mkdir -p ~/.config/systemd/user && cp systemd/scenesaver-power.service ~/.config/systemd/user/
omarchy plugin enable tesmaker.idle
systemctl --user enable --now scenesaver-power.service
omarchy restart shell
```

This takes the place of Omarchy's own idle service, so it decides when your computer locks. Try it, and see
that it locks, before you rely on it. `scenesaver-power` writes the times into the `idle` part of
`~/.config/omarchy/shell.json`, and on battery it suspends the computer some minutes after it locks.

**To undo:** `systemctl --user disable --now scenesaver-power.service`, `omarchy plugin disable tesmaker.idle`,
`omarchy plugin disable tesmaker.idlescene`, delete the links and the service file, `omarchy restart shell`.

**Lock screen stays lit** in the applet does nothing with Omarchy's own lock screen.

## How to play

Anyone can join once the scene is interactive. Keyboard players join on their
first key. Esc always leaves; Q does too, except in Burrow, where it swaps the gun.

### Snow

| Player | Looks like | Move | Jump | Drop through a platform |
|---|---|---|---|---|
| Mouse | snowball with a **red** cap (red scarf as a snowman) | move the pointer; it heads there | click | — |
| Keyboard 1 | **blue** cap | **A** / **D** | **W** or **Space** | **S** |
| Keyboard 2 | **green** cap | **Left** / **Right** | **Up** or **Enter** | **Down** |

- **Goal:** plant your flag higher than anyone else's. The highest flag on the
  screen has a gold top.
- You are a snowball. Eat the big six-armed **crystals** that drift down and lie
  about for 24 s; ordinary flakes and other snowballs are not food. Eight or so
  make you a snowman.
- A snowman also eats snowballs and smaller snowmen, and must keep away from
  bigger ones. At full size it gets a gold star and 12 seconds to climb (the
  computer's get 6). Then it plants its flag where it stands, bursts into
  crystals, and you start again as a snowball from that flag. Planting next to
  somebody else's flag takes it down. Five flags each at most; the oldest goes.
- **Jump again in the air** for one extra hop. It also breaks a fall. Let go of
  the key early for a low jump. The mouse jumps as high as the pointer is, and a
  click well below you drops you through the platform.
- **Land on somebody's head**, snowmen too, to knock crystals out of them.
- Falls: about 460 to 500 px does no harm (deep snow is softer still). Further
  cracks off a quarter of you as crystals and stuns you briefly. Only nearly
  twice that far is a splat.
- Eaten or splatted, you come back after 3 seconds, at your newest flag.
- Leave your character alone for a few seconds (4 s for the mouse) and it looks
  after itself.
- Scenery: snow piles on the ground and slides when a slope gets too steep;
  pines sprout on the pile, catch snow on their boughs and shed it around them,
  and get buried as the pile rises, with new ones sprouting elsewhere later.

### Rain / fish tank

| Player | Looks like | Swim | Burst of speed |
|---|---|---|---|
| Mouse | **teal** fish with a yellow fin | move the pointer; it swims there | click |
| Keyboard 1 | **pink** fish | **W A S D** | **Space** |
| Keyboard 2 | **green** fish | **Arrow keys** | **Enter** |

- Rain first washes the text and icons off your screen; what washes off sinks
  as silt and builds up the sand floor. The water rises, and whatever it
  reaches becomes the tank. Platform sections turn into rock ledges with coral,
  which are solid; fish swim round them, crabs walk them, eggs are laid on them.
- **Goal:** fill the reef with your pearls. Eat smaller fish until you are full
  size (the marker over you turns gold). A shell in your colour opens and glows
  somewhere on the reef; swim to it to leave a pearl there for good. You start
  small again from that shell, with two young of your colour following (five at
  most). Eight pearls each stay; then the oldest goes.
- Your **young** are spare lives: a hunter that catches you gets one of them.
- Dots over fish near you: **your colour** is food, **red** can eat you,
  **amber** is poison.
- **Minnows** school; charging into a school mostly misses.
- **Puffers** are poisonous: eat one and you get sick, shrink, can be eaten by
  smaller fish for about 14 s, and afterwards avoid that colour.
- **Mimics** wear the puffer's warning colours but are harmless.
- **Pike** wait in cover (under ledges, in kelp) and lunge.
- Small fish hide in kelp and under ledges. Fed fish lay eggs on ledges;
  minnows and young hunters eat other kinds' eggs. Dead fish sink and crabs
  fetch them.
- Eaten, you come back after 3 seconds, at your newest pearl. Leave your fish alone for a few seconds
  and it looks after itself.

### Worms

One player. The keys move the worm with the **red** scarf, the mouse aims. It moves,
shoots and digs.

| Do | With |
|---|---|
| Walk; swing on the rope | **A** / **D** |
| Jump, dig up; reel the rope in | **W** |
| Dig toward the pointer (without a mouse, down); let the rope out | **S** |
| Jump; let go of the rope with a hop | **Space** or **Z** |
| Dig toward the pointer | **E**, or hold one way and press the other |
| Shoot | **left button** or **X** |
| Rope, for as long as it is held | **right button**, **Shift** or **C** |
| Change guns | **wheel**, **Q**, or **1** to **3** |
| Load | **R** (an empty gun loads by itself) |

Without a mouse the arrow keys walk and tilt the aim. Esc leaves (Q does not, here).

1. **Chaingun:** a stream of small bullets.
2. **M79:** one lobbed round that goes off on whatever it hits, and throws you too. Each
   has a colour of its own.
3. **Dirt gun:** puts earth back: bridges, cover, or somebody else's tunnel filled in.

The rope is never in hand, it is always on its own button.

**The strip** on the bottom edge (`shell/BurrowPanel.qml`, 24 px) shows the three guns, the
one in hand by name with a line for what is loaded, and the main keys, or the arrow-key
ones for whoever plays without a mouse. It comes up with the first input and fades after
3 s without any. After 15 s of playing the keys go and only the guns stay; they are back
the next time it comes up. It thins out while your worm is behind it. The scene has no gamepad support.

While somebody plays, the other worms come for whoever is nearest. The bar over a head
is its health, the one under it shows a gun loading. A beaten worm comes apart in dark
red lumps, and digs out again after 2.5 s. Leave your worm alone for 8 s and it plays by
itself.

## Changing it

| Path | What it is |
|---|---|
| `bin/scenesaver` | The launcher (Python): takes the picture of the screens, plans the platforms, starts the scene. See `bin/README.md`. |
| `shell/` | The scenes: Quickshell QML and shaders. See `shell/README.md`. |
| `burrow/` | The worms' world: a Rust core and a C++ QML module. |
| `plugin/tesmaker.idlescene/` | The bar applet. |
| `plugin/tesmaker.idle/`, `bin/scenesaver-power`, `systemd/` | Starting by itself, and the times. |
| `tests/lock/run.sh`, `plugin/tesmaker.idle/tests/run.sh` | Tests, off screen. They never lock your session. |
| [docs/how-it-works.md](docs/how-it-works.md) | Settings, design and known problems. |

To add a scene, put its QML file in `shell/` and one line in `SCENES` in `bin/scenesaver`; the shell and the
applet read that list.

## Credits

`plugin/tesmaker.idle` is changed from Omarchy's idle service, copyright (c) David Heinemeier Hansson, MIT
license: see `plugin/tesmaker.idle/LICENSE`.

## License

MIT, see [LICENSE](LICENSE).
