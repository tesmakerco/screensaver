# Make your own vivarium for Desktoporama

Desktoporama is a library of vivariums. A vivarium is a screensaver with something living in it. It comes up when nobody has
touched the computer for a while. It can be
something to look at, something that happens to your desktop, or a game you can walk up to.

You need two files: `vivarium.json` (what it is, and its settings) and `scene.js` (what it
draws). The applet builds the settings page from the first one, so you never write any buttons.

**Asking an agent to make one?** Say: *Read vivariums/README.md and make me a vivarium:*
and then your idea. This page is all it needs.

## Do this

1. `scenesaver new "Night garden"` makes a folder that already works (fireflies) and prints
   where it is: `~/.local/share/scenesaver/vivariums/night-garden`.
2. Change `vivarium.json` and `scene.js`.
3. `scenesaver check night-garden` runs it without a screen and says what is wrong, line by
   line. Carry on until no line starts with `NO`.
4. `scenesaver check night-garden --seconds 30 --picture /tmp/look.png` saves what it looks
   like after 30 seconds. **Look at it.** Add `--play` for when somebody plays, `--look "Swarm"`
   or `--set many=200` for other settings. `--speed 16` takes the screen over in 75 seconds, so
   `--speed 16 --seconds 80` shows the end of it.
5. Save a good picture as `preview.jpg` in the folder, 16:9, about 640 wide. The applet shows it.
6. `scenesaver start night-garden` runs it for real. It is in the applet too, next time you
   open it. Esc ends it.

The folder's name is its id. Changing it later loses the settings people picked.

## vivarium.json

```json
{
  "format": 1,
  "name": "Night garden",
  "by": "you",
  "version": 1,
  "about": "Moths come to the lamp. Click to light another one.",
  "start": "quiet",
  "sees": "nothing",
  "uses": ["takeover", "play"],
  "goal": "Keep every moth near a lamp.",
  "controls": [["Mouse", "carry the lamp"], ["Click", "light another"]],
  "tips": ["Six lamps at most. The oldest goes out."],
  "settings": [
    { "id": "moths", "type": "slider", "name": "Moths", "default": 30, "min": 5, "max": 90, "step": 5 }
  ],
  "looks": [{ "name": "Crowded", "set": { "moths": 90 } }]
}
```

| Key | What to put |
|---|---|
| `name` | At most 24 letters. |
| `about` | One or two plain sentences, at most 140 letters. Say what happens, and what you can do. |
| `start` | `quiet`: it begins on top of the desktop, which stays in view until you cover it. `open`: it fills the screen from the first moment, so call `draw.clear` in every frame. |
| `sees` | How much of the desktop it is given. `nothing`, `shapes` (where the words and windows are, not what they say) or `picture` (also the picture of the desktop). Ask for the least that works; its page in the applet tells people which it is. |
| `uses` | `takeover` if it slowly takes the screen over, so the shared takeover speed shows on its page. `play` if somebody can play with it. Both, one or `[]`. |
| `controls` | What to press, in pairs, at most 10, each part at most 60 letters. Needed with `play`, and only then. |
| `goal`, `tips` | The rest of its **How to play**, which the applet shows with the controls. `goal`: what you are trying to do, one line of at most 90 letters. `tips`: at most 6 lines of at most 100 letters, only what you could not guess. |
| `settings` | At most 16. Three to six is better. See below. |
| `looks` | Named sets of settings, such as Gentle or Blizzard. One press in the applet. Settings a look leaves out go to their defaults. |

### Settings

Every setting has an `id` (never shown), a `type`, a `name` (at most 30 letters), a `default`,
and maybe a `note` (at most 110 letters) when the name alone is not clear.

| `type` | In the applet | Also needs | In `w.settings` |
|---|---|---|---|
| `switch` | on or off | | `true` or `false` |
| `slider` | a slider | `min`, `max`, maybe `step` and `unit` (`"%"`) | a number |
| `choice` | pick one | `options`: `[{ "value": "calm", "label": "Calm" }, ...]` | the value |
| `many` | pick several | `options`, maybe `least` (how many must stay on) | a list of values |
| `colour` | a colour | | `"#d8ff6a"` |
| `text` | a line to type | maybe `longest` (40 unless you say) | the text |

**What makes a good setting**

- Name what people see: "Wind", "Fish", "Blood". Not "Spawn rate" or "Turbulence factor".
- Every setting must change something you can notice within a minute. If not, leave it out.
- Every value must look good, both ends of each slider too. The checker tries them all.
- The defaults are the vivarium at its best. Most people never change them.
- Do not add a setting for what the applet already does for every vivarium: when it comes up,
  locking, the screen going dark, sleep, battery, films, takeover speed, and when play begins.
  The checker refuses those.
- To rename an `id` later, keep the old one in `"was": ["oldId"]`, so nobody loses their pick.

## scene.js

Plain JavaScript, no modules. Write the functions you need; the others can be left out.

| Function | When it runs |
|---|---|
| `start()` | Once. The size and the settings are ready. |
| `frame(dt)` | For every picture, about 60 a second. `dt` is the seconds since the last one. Everything is drawn afresh each time. |
| `press(x, y, button)`, `release(x, y, button)` | A mouse button: 0 left, 1 right. Only while it can be played. |
| `move(x, y)`, `wheel(by)` | The mouse, while it can be played. |
| `key(name, down)` | A key, while it can be played: `left right up down space enter shift ctrl tab backspace`, letters and digits. Esc always leaves. |

### `w`, the world

| | |
|---|---|
| `w.width`, `w.height` | The screen. Work out every position from these. |
| `w.time` | Seconds since it began. |
| `w.takeover` | 0 at the start, 1 when the screen should be fully taken. Follows the shared takeover speed. |
| `w.canPlay`, `w.playing` | It may be played now; somebody is playing now. Show controls or a player only while `playing`. |
| `w.mouse` | `x`, `y`, `down`, and `here` (false when it is on another screen). |
| `w.keys` | `w.keys.left` is true while that key is held. |
| `w.settings` | By id. Changing them in the applet starts the vivarium afresh next time. |
| `w.words` | `[{x, y, w, h}]`, where there is writing. Needs `shapes` or `picture`. May be empty. |
| `w.windows`, `w.videos` | The same, for windows and for videos that are playing. Keep off the videos. |
| `w.saved` | What `save(...)` kept last time, or `null`. |
| `w.screen` | `number`, `count`, `main`. Each screen runs its own copy. |

### `draw`

Sizes are in pixels, colours are `"#rrggbb"`, `alpha` is 0 to 1 and can be left out. Later
things cover earlier ones.

| | |
|---|---|
| `draw.clear(color, alpha)` | The whole screen. |
| `draw.rect(x, y, wide, high, color, alpha, corner)` | |
| `draw.circle(x, y, r, color, alpha)` | |
| `draw.ring(x, y, r, thick, color, alpha)` | |
| `draw.glow(x, y, r, color, alpha)` | Bright in the middle, nothing at the edge. |
| `draw.line(x1, y1, x2, y2, thick, color, alpha)` | |
| `draw.path([x, y, x, y, ...], thick, color, alpha, closed)` | A line through many points. |
| `draw.shape([x, y, x, y, ...], color, alpha)` | Filled, at most 400 corners. |
| `draw.text(text, x, y, high, color, alpha, align)` | `y` is the middle. `align` is `"left"`, `"middle"` or `"right"`. |
| `draw.image("moth.png", x, y, wide, high, alpha, turn)` | A png or jpg next to scene.js. |
| `draw.screen(sx, sy, sw, sh, x, y, wide, high, alpha, turn)` | A piece of the desktop, put somewhere else. It goes dark in the second half of the takeover, as the desktop does. Needs `picture`. |
| `draw.wipe(x, y, wide, high, alpha)` | That place with its writing gone: lay it over a word to make the word disappear. Needs `picture`. |
| `draw.pixels(name, across, down, data, x, y, wide, high, smooth)` | Your own grid of pixels: a `Uint8ClampedArray`, four numbers each. Good for smoke, sand, water. |
| `draw.at(x, y, turn, size, function () { ... })` | Draws what is inside moved, turned and resized. |

Also there: `random()`, `random(most)`, `random(least, most)`, `pick(list)`, `mix(a, b, t)`,
`clamp(v, least, most)`, `noise(x, y)` (smooth, 0 to 1), `log(...)` (shown by `check`),
`save(anything)`.

## What makes a good one

- **Creep up.** With `quiet`, begin with so little that people wonder if they saw it. Let
  `w.takeover` bring the rest.
- **Use what is there.** Snow that lies on the words, or ants that carry them off, beats
  anything that only covers the screen.
- **Takeover is not game speed.** Let `w.takeover` decide how much there is. Things that move
  go by `dt`, so they are as fast at every takeover speed and on every computer.
- **Look good with nobody there.** It plays itself most of the time. It can be up for hours, so
  it must not run out, fill up or slow down: put a limit on every list.
- **If it can be played, make it clear in ten seconds**, and show the controls only then.
- **Muted beats bright.** It is on in a dark room. No flashing.
- **Keep it light.** `check` says how long a picture takes. Under 4 ms is good, over 8 is refused.

## What it cannot do

It runs in a closed box: no internet, no files but the pictures in its own folder and what it saved itself, no programs,
no clipboard, no typing that was not meant for it. One that hangs or breaks is taken down and
snow takes over; locking still works. There are limits on how long it may think, how much it may draw
and how big its pictures and what it saves may be, but not on the memory its variables use. One that `sees` the `picture` has no way to
send it anywhere. The box is part of the screensaver itself, not a program of its own, so still
read `scene.js` before you run one from somebody you don't know.

Not there yet: sound, 3D and shaders. Snow, Rain and Worms are built in and are not made this way.

## To read

`template/` is the small one to start from. `ants/` is a full one: it uses the desktop's picture,
takeover, play, five settings and three looks. To share one, share its folder.

## For agents

1. Read this page, then `template/scene.js`. Read `ants/scene.js` only if yours uses the desktop.
2. `scenesaver new "NAME"`, and work only in the folder it prints.
3. After each change run `scenesaver check ID --seconds 10`. Fix every `NO`.
4. Open the `--picture` after 5 and 30 seconds and with `--speed 16 --seconds 80`, with and without `--play`, and once for each
   look. Judge it as a picture: can you tell what it is, is it good to look at, is it finished?
5. Save `preview.jpg`.
6. Hand over: the id, one picture, and what each setting does in a line. Do not start it on the
   person's screen or change their applet settings unless they ask.
