# Desktoporama for Omarchy

An add-on for people who use [Omarchy](https://github.com/basecamp/omarchy): a library of vivariums that
plugs into its bar. On any other Linux desktop you want the main app,
[Desktoporama](https://github.com/tesmakerco/desktoporama). A vivarium is a screensaver with something
living in it. Leave the computer alone and it slowly takes over your desktop: snow piles up on your
windows, rain washes the text away and fills a fish tank, worms dig it all up, or ants carry your words
off. You can watch, or join in.

![Snow piling up over a desktop](docs/snow.jpg)

| Rain and the fish tank | Worms | Ants |
|---|---|---|
| ![Rain](docs/rain.jpg) | ![Worms](docs/worms.jpg) | ![Ants](vivariums/ants/preview.jpg) |

The applet in the bar picks what comes up and when, when the computer locks, and when the screens go
off, plugged in and on battery. Every vivarium has a page there with its own settings, its looks and how
to play it.

The main app has a window of its own and needs nothing from Omarchy. It has Snow, Rain and Worms, but not
yet Ants, the settings or vivariums of your own.

## Make your own

A vivarium is two files. Give your agent [the guide](vivariums/README.md) and tell it your idea, or read it
yourself:

```
scenesaver new "Night garden"        # a folder that already works, to change
scenesaver check night-garden        # runs it without a screen and says what is wrong
scenesaver start night-garden
```

Read the `scene.js` of one you got from somebody else before you run it. It runs in a closed box without
internet, and gets at no files but its own, but that box is part of the screensaver's own process.

## What it needs

Omarchy 4's bar, lock screen and commands. It was made with the Omarchy 4.0.6 packages on another
Arch-based system with Hyprland. It has not been tried on a full Omarchy install, or with any other
version, so reports are welcome. Also `grim`, Python 3, and for Worms, Ants and your own ones Qt 6.5 or
later with its headers, CMake and a C++ compiler. Worms also needs Rust. On Arch:

```
sudo pacman -S --needed base-devel cmake rust qt6-base qt6-declarative grim libpulse
```

## Install

From the folder you cloned this into:

```
burrow/build.sh                                   # Worms; without it that one turns into snow
box/build.sh                                      # Ants and your own; without it they turn into snow
mkdir -p ~/.local/bin ~/.config/omarchy/plugins
ln -s "$PWD/bin/scenesaver" ~/.local/bin/scenesaver
ln -s "$PWD/plugin/tesmaker.idlescene" ~/.config/omarchy/plugins/
omarchy plugin enable tesmaker.idlescene right
```

Now **Try it now** in the applet, or `scenesaver start snow` (or `wet` for Rain, `burrow` for Worms, `ants`),
starts one. Esc leaves.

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

**Once locked, dark after** in the applet does nothing with Omarchy's own lock screen.

## Update

This was called Idle Scenes for Omarchy. Your settings, the links above and the commands stay as they are.
In the folder you cloned:

```
git pull
burrow/build.sh && box/build.sh
omarchy restart shell
```

Until both are built again, Worms plays without its new settings and Ants shows snow. Locking is not
affected. GitHub sends the repo's old address on to this one.

## How to play

The applet has this too, for each vivarium. Anyone can join once it is interactive. Keyboard players join on their
first key. Esc always leaves; Q does too, except in Worms, where it swaps the gun, and in
Ants and made ones.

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

### Ants

Nobody wins. **Click** drops a crumb, **right click** blows the ants away. They go for crumbs before your
words, and the nest grows with everything they bring home.

## Changing it

| Path | What it is |
|---|---|
| `bin/scenesaver` | The launcher (Python): takes the picture of the screens, plans the platforms, starts the scene. See `bin/README.md`. |
| `vivariums/` | One folder for each vivarium: what it is, its settings, looks and how to play. With [the guide](vivariums/README.md), a starter in `template/`, and Ants. |
| `bin/vivariums.py` | Reads and checks those folders, and the ones in `~/.local/share/scenesaver/vivariums`. |
| `shell/` | Snow, Rain and Worms on screen: Quickshell QML and shaders. See `shell/README.md`. |
| `box/` | The closed box that Ants and made vivariums run in, and the checker. |
| `burrow/` | The worms' world: a Rust core and a C++ QML module. |
| `plugin/tesmaker.idlescene/` | The bar applet. |
| `plugin/tesmaker.idle/`, `bin/scenesaver-power`, `systemd/` | Starting by itself, and the times. |
| `tests/lock/run.sh`, `plugin/tesmaker.idle/tests/run.sh` | Tests, off screen. They never lock your session. |
| [docs/how-it-works.md](docs/how-it-works.md) | Settings, design and known problems. |

To add a vivarium, follow [the guide](vivariums/README.md). The launcher and the applet need no change.

## Credits

`plugin/tesmaker.idle` is changed from Omarchy's idle service, copyright (c) David Heinemeier Hansson, MIT
license: see `plugin/tesmaker.idle/LICENSE`.

## License

MIT, see [LICENSE](LICENSE).
