import QtQuick

// Rain, then a tank.
//   The launcher hands over the same plan as for snow: sections (whatever stands
//   out on screen, boxed) and which of them are platforms.
//   Above the water: a raindrop that hits a section leaves a wet spot there and
//   a bead that trickles down through the writing, thinning the ink along its
//   path, then drips off the bottom edge. A section that has had enough runs off
//   altogether. Nothing is erased except where water has been.
//   What is washed off is carried down: it sinks through the water as silt and
//   settles where it lands, so the sand floor builds up under the busiest parts
//   of the screen.
//   The water rises with the rain. What it reaches becomes the tank: platform
//   sections turn into rock ledges (solid: fish go round them, crabs walk them,
//   eggs are laid on them, weed grows on them), other writing dissolves into
//   silt and feeds kelp on the floor below.
//   In the water: bigger eats smaller, with exceptions. Minnows school (a charge
//   into a school mostly misses). Puffers are poisonous: whoever eats one sickens,
//   shrinks, can be eaten by smaller fish for a while, and never touches that
//   colour again. Mimics wear the same colours and are harmless. Small fish hide
//   in kelp and under ledges. A pike waits in cover and lunges. Fed fish lay eggs
//   on ledges; minnows and young hunters eat them. The dead sink and crabs clean up.
//   The game: a player eats smaller fish until it is full grown, then an open
//   shell lights up somewhere on the reef. Reaching it leaves the player's pearl there for
//   good; it starts again small, with two young of its colour in tow (five at
//   most). A hunter that catches the player gets one of the young instead. Near a
//   player, a dot over a fish says what it is: the player's colour is food, red
//   is danger, amber is poison.
//   Players: the pointer steers one fish (click = burst of speed); WASD + Space a
//   second; arrows + Enter a third. A keyboard player joins on its first key.
Item {
  id: scene

  property var app: null
  property var info: null
  property bool ready: false
  property bool waiting: false
  property var s: null
  readonly property string hint: "Eat smaller fish  ·  grow to full size  ·  reach the glowing shell to leave your pearl"
  readonly property real fullLen: 84
  property real clock: 0
  property int gw: 1
  property int gh: 1
  property real waterY: height
  readonly property bool hasShot: !!(info && info.shot && info.backdrop && info.fog)
  property vector4d r0: Qt.vector4d(0, -9, 0, 0)
  property vector4d r1: Qt.vector4d(0, -9, 0, 0)
  property vector4d r2: Qt.vector4d(0, -9, 0, 0)
  property vector4d r3: Qt.vector4d(0, -9, 0, 0)
  property vector4d r4: Qt.vector4d(0, -9, 0, 0)
  property vector4d r5: Qt.vector4d(0, -9, 0, 0)

  // len0..len1 at birth, max grown, v cruising px/s, cap and min population,
  // eggs = meals before laying (0 never), warn = wears warning colours
  readonly property var species: [
    { name: "minnow", len0: 13, len1: 17, max: 21, v: 125, cap: 18, min: 8, eggs: 6, warn: false },
    { name: "hunter", len0: 24, len1: 30, max: 92, v: 150, cap: 7, min: 3, eggs: 3, warn: false },
    { name: "puffer", len0: 22, len1: 26, max: 30, v: 55, cap: 4, min: 2, eggs: 7, warn: true },
    { name: "mimic", len0: 20, len1: 24, max: 28, v: 110, cap: 4, min: 2, eggs: 7, warn: true },
    { name: "pike", len0: 70, len1: 82, max: 100, v: 70, cap: 2, min: 1, eggs: 0, warn: false },
    { name: "crab", len0: 26, len1: 32, max: 44, v: 42, cap: 3, min: 3, eggs: 0, warn: false }
  ]
  readonly property var heroTones: ["#2fb7a6", "#d05fb0", "#9ccc3c"]

  onWidthChanged: if (waiting) begin()
  onHeightChanged: if (waiting) begin()

  // What is set on this vivarium's own page in the applet (vivariums/*/vivarium.json).
  function opt(key, usual) { return app && app.opt ? app.opt(key, usual) : usual }
  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

  function begin() {
    var W = width, H = height
    if (ready) return
    waiting = !(W > 0 && H > 0)
    if (waiting) return
    gw = Math.max(8, info.gw)
    gh = Math.max(8, info.gh)
    var speed = app.speed, cell = W / gw, cellY = H / gh, i, c, y
    var S = {
      W: W, H: H, cell: cell, cellY: cellY, map: new Uint16Array(gw * gh), nb: 0,
      drops: [], active: 0, drips: [], beads: [], plank: [], spray: [], silt: [], bub: [],
      fish: [], eggs: [], kelp: [], algae: [], ledges: [], fades: [],
      ops: [], stateAt: 0, wetAt: -100, reefAt: 0, rockAt: 0, rockDirty: false, relaxAt: 0, bubAt: 0,
      L: 0, want: 0, ink: null, landed: 0, dropTime: 0, fixed: false, ripI: 0, ripAt: 0,
      checkAt: 0, logAt: 0, arriveAt: 3, px: -1, py: -1, pointerAt: -100, grow: 0,
      sand: new Float32Array(gw), room: 1, eaten: 0, shells: [], pearls: 0, saved: 0, pipAt: 0, poisoned: 0, lunges: 0,
      schools: [{ x: W * 0.3, y: H, tx: W * 0.3, ty: H, at: 0 }, { x: W * 0.7, y: H, tx: W * 0.7, ty: H, at: 0 }],
      // players: 0 pointer, 1 WASD + Space, 2 arrows + Enter
      players: [
        { fish: null, at: 2, joined: true, l: false, r: false, u: false, d: false, keyAt: -100 },
        { fish: null, at: 0, joined: false, l: false, r: false, u: false, d: false, keyAt: -100 },
        { fish: null, at: 0, joined: false, l: false, r: false, u: false, d: false, keyAt: -100 }
      ]
    }

    // sections
    var secs = info.sections || [], n = Math.min(secs.length, 30000), area = 0
    S.nb = n
    S.bX0 = new Int16Array(n); S.bY0 = new Int16Array(n); S.bX1 = new Int16Array(n); S.bY1 = new Int16Array(n)
    S.bM = new Float32Array(n); S.bCap = new Float32Array(n); S.bSilt = new Float32Array(n)
    S.bSt = new Uint8Array(n)      // 0 taking rain, 1 reef rock, 2 washed off
    S.bPass = new Float32Array(n)  // how likely a drop is to go by
    S.bPlat = new Uint8Array(n); S.bFlood = new Uint8Array(n)
    for (i = 0; i < n; i++) {
      var q = secs[i], a = (q[2] - q[0] + 1) * (q[3] - q[1] + 1)
      S.bX0[i] = q[0]; S.bY0[i] = q[1]; S.bX1[i] = q[2]; S.bY1[i] = q[3]
      S.bCap[i] = a * (0.8 + Math.random() * 0.5)
      S.bSilt[i] = a
      area += a
      for (y = q[1]; y <= q[3] && y < gh; y++)
        for (c = q[0]; c <= q[2] && c < gw; c++) if (!S.map[y * gw + c]) S.map[y * gw + c] = i + 1
    }
    // All that writing, washed down, makes about this much more sand (px deep on
    // average); bSilt is each section's share, in px of depth times columns.
    var siltK = area > 0 ? Math.min(1.2, 46 * gw / area) : 0
    for (i = 0; i < n; i++) S.bSilt[i] *= siltK
    // a window left clear for a playing video is a solid block in the tank
    var holes = info.holes || []
    for (i = 0; i < holes.length; i++)
      S.ledges.push({ xa: holes[i][0], xb: holes[i][0] + holes[i][2], y: holes[i][1], yb: holes[i][1] + holes[i][3],
        born: -10, seed: 1, hole: true })
    var plan = info.platforms || []
    for (i = 0; i < plan.length; i++) if (plan[i].length > 3 && plan[i][3] >= 0 && plan[i][3] < n) S.bPlat[plan[i][3]] = 1

    // the floor to start with: low dunes
    var p1 = Math.random() * 6.28, p2 = Math.random() * 6.28, p3 = Math.random() * 6.28
    for (c = 0; c < gw; c++)
      S.sand[c] = 15 + 6 * Math.sin(c * 0.021 + p1) + 4 * Math.sin(c * 0.057 + p2) + 2 * Math.sin(c * 0.16 + p3)

    // rain: longer, thicker streaks and more of them at higher speed
    var big = 1.3 * Math.pow(speed, 0.3)
    var count = Math.round(clamp(W * H / 9000 * Math.pow(speed, 0.3), 100, 700) * clamp(opt("rain", 100) / 100, 0.3, 2))
    S.top = clamp(opt("level", 56) / 100, 0.15, 0.9)
    S.kinds = opt("fish", species.map(function(k) { return k.name }))
    S.crowd = { few: 0.5, lots: 1.8 }[opt("howMany", "some")] ?? 1
    S.weedy = { none: 0, thick: 2.2 }[opt("kelp", "some")] ?? 1
    // above speed 4 it also falls visibly faster and soaks sooner
    var rush = speed > 4 ? Math.sqrt(speed / 4) : 1
    for (i = 0; i < count; i++) {
      var z = 0.4 + Math.random() * 0.6, len = (10 + z * 16) * big
      S.drops.push({ x: 0, y: 0, z: z, vy: (800 + z * 600) * rush, len: len, on: false, cy: -1, skip: 0, aim: 0,
        item: dropComp.createObject(rainLayer, { width: Math.max(1.2, z * 1.6 * big), height: len, color: Qt.rgba(0.81, 0.89, 0.95, 0.22 + z * 0.4) }) })
    }
    // the thin, faint ones first: they are the first few to fall
    S.drops.sort(function(a, b) { return a.z - b.z })
    // The water is what the rain brings: each drop that reaches it lifts it a
    // little, set so the tank is half the screen in about 20 minutes at speed 1
    // (a bit faster than that once it pours, to make up for the slow start).
    S.count = count
    S.needRise = 1.036 * S.top * H * speed / 1200
    // Harder rain stirs up no more food: fish grow and breed as they would at speed 4.
    S.food = clamp(W * H / 9000 * Math.pow(4, 0.3), 100, 700) / (count * rush)
    S.rise = S.needRise / (count * 0.4)
    S.wetV = 0.028 * Math.pow(speed, 0.7) * rush     // what one drop adds to a section's soaking
    S.wetA = 0.008 * Math.pow(speed, 0.6) * rush    // how much one drop soaks the spot it lands on

    for (i = 0; i < 90; i++) S.drips.push({ on: false, x: 0, y: 0, vy: 0, row: -1, skip: 0, silt: 0, item: dripComp.createObject(rainLayer) })
    for (i = 0; i < 90; i++) S.beads.push({ on: false, x: 0, y: 0, v: 0, row: -1, j: 0, left: 0, ph: 0, hold: 0, ink: 0, item: beadComp.createObject(rainLayer) })
    for (i = 0; i < 160; i++) S.plank.push({ on: false, x: 0, y: 0, ph: Math.random() * 6.28, born: 0, item: plankComp.createObject(plankLayer) })
    for (i = 0; i < 140; i++) S.silt.push({ on: false, x: 0, y: 0, v: 0, ph: Math.random() * 6.28, m: 0, item: siltComp.createObject(plankLayer) })
    for (i = 0; i < 90; i++) S.spray.push({ on: false, x: 0, y: 0, vx: 0, vy: 0, life: 0, item: sprayComp.createObject(rainLayer) })
    for (i = 0; i < 60; i++) S.bub.push({ on: false, x: 0, y: 0, v: 0, ph: 0, item: bubComp.createObject(bubLayer) })
    // some kelp on the floor from the start; it shows as the water covers it
    for (i = 0; i < Math.round(W / 300 * S.weedy); i++)
      S.kelp.push({ x: Math.random() * W, y: 0, floor: true, h: 60 + Math.random() * 120, ph: Math.random() * 6.28, born: -100 })
    s = S
    ready = true
  }

  // ---- the floor -------------------------------------------------------
  function floorY(x) {
    var S = s, c = x / S.cell - 0.5, i = Math.floor(c)
    if (i < 0) return S.H - S.sand[0] * S.grow
    if (i >= gw - 1) return S.H - S.sand[gw - 1] * S.grow
    var t = c - i
    return S.H - (S.sand[i] * (1 - t) + S.sand[i + 1] * t) * S.grow
  }

  // Silt of volume m settles at x: a small hump, a few columns wide.
  function settle(x, m) {
    var sand = s.sand, c = Math.floor(x / s.cell), w = [0.02, 0.05, 0.09, 0.14, 0.18, 0.2, 0.18, 0.14, 0.09, 0.05, 0.02]
    for (var k = -5; k <= 5; k++) {
      var i = c + k
      if (i >= 0 && i < gw) sand[i] += m * w[k + 5] / 1.16
    }
  }

  function kelpY(k) { return k.floor ? floorY(k.x) + 2 : k.y }

  // Which cells have writing in them (not just the box round it): the capture less
  // the painted-out copy. ctx is a canvas of one pixel per cell, wiped afterwards.
  // Shrinking a picture that far picks single pixels and misses thin strokes, so
  // the capture is averaged from 16 draws, each shifted by part of a cell.
  function findInk(ctx) {
    ctx.drawImage(plainImg.source, 0, 0, gw, gh)
    var was = ctx.getImageData(0, 0, gw, gh).data
    for (var o = 0; o < 16; o++) {
      ctx.globalAlpha = 1 / (o + 1)
      ctx.drawImage(shotImg.source, (o % 4 - 1.5) / 4, (Math.floor(o / 4) - 1.5) / 4, gw, gh)
    }
    ctx.globalAlpha = 1
    var S = s, px = ctx.getImageData(0, 0, gw, gh).data, map = S.map, ink = new Uint8Array(gw * gh), has = new Uint8Array(S.nb + 1)
    for (var i = 0, k = 0; i < ink.length; i++, k += 4)
      if (map[i] && Math.abs(px[k] - was[k]) + Math.abs(px[k + 1] - was[k + 1]) + Math.abs(px[k + 2] - was[k + 2]) > 30) { ink[i] = 1; has[map[i]] = 1 }
    // too faint to make out: the whole box counts, or no rain would ever land there
    for (i = 0; i < ink.length; i++) if (map[i] && !has[map[i]]) ink[i] = 1
    S.ink = ink
    // In the thick of a picture (pieces packed all the way down, but not one solid
    // panel) most drops go by, or the top rows would catch all the rain and go as a strip.
    for (var j = 0; j < S.nb; j++) {
      var on = 0, boxed = 0, x0 = S.bX0[j], w = S.bX1[j] - x0
      for (var t = 0; t < 120; t++) {
        var r = S.bY1[j] + 1 + Math.floor(t / 3)
        if (r >= gh) break
        i = r * gw + x0 + (w * (1 + t % 3) >> 2)
        if (map[i]) boxed++
        on += ink[i]
      }
      if (boxed > 48 && on < boxed * 0.94) S.bPass[j] = 0.93
    }
    if (app.test) { var n = 0, m = 0; for (i = 0; i < ink.length; i++) { n += ink[i]; if (map[i]) m++ } console.log("rain ink cells=" + n + "/" + m) }
  }

  // ---- rain on sections ------------------------------------------------
  // A drop (or a drip from above) lands on section j at px x, grid row.
  function hit(j, x, row, v, r) {
    var S = s
    S.bM[j] += v
    S.ops.push(0, x / S.cell, row + Math.random(), r, Math.min(1, S.wetA * r))
    S.wetAt = clock
    if (S.bM[j] >= S.bCap[j]) { washOff(j); return }
    // and a bead runs on down through it
    var list = S.beads
    for (var i = 0; i < list.length; i++) {
      var b = list[i]
      if (b.on) continue
      b.on = true; b.x = x; b.y = (row + 0.5) * S.cellY; b.row = row; b.j = j
      b.v = 45 + Math.random() * 75; b.left = 26 + Math.random() * 90; b.ph = Math.random() * 6.28
      b.hold = 0.2 + Math.random(); b.ink = 1
      b.item.visible = true
      return
    }
  }

  // A drop starts out again at the top. While the rain is still light most drops
  // are meant for some piece of writing, anywhere on the screen, and pass the rest.
  function spawn(d, wind, light) {
    var S = s
    d.x = Math.random() * S.W; d.y = -d.len - Math.random() * 300; d.cy = -1; d.skip = 0; d.aim = 0
    if (S.nb === 0 || Math.random() > light) return
    for (var k = 0; k < 6; k++) {
      var j = Math.floor(Math.random() * S.nb)
      if (S.bSt[j] !== 0) continue
      d.aim = j + 1
      var x = (S.bX0[j] + Math.random() * (S.bX1[j] - S.bX0[j] + 1)) * S.cell
      d.x = clamp(x - wind * d.z * (S.bY0[j] * S.cellY - d.y) / d.vy, 0, S.W - 1)
      return
    }
  }

  // Soaked through: what is left of the section runs off, and drips fall from it.
  function washOff(j) {
    var S = s
    if (S.bSt[j] !== 0) return
    S.bSt[j] = 2
    S.fades.push({ j: j, n: 9 })
    var w = S.bX1[j] - S.bX0[j] + 1, n = clamp(Math.round(w / 4), 1, 6)
    for (var k = 0; k < n; k++)
      drip((S.bX0[j] + (k + Math.random()) * w / n) * S.cell, (S.bY1[j] + 1) * S.cellY, j + 1, Math.random() * 1.6, S.bSilt[j] / n)
    S.bSilt[j] = 0
    // a broad patch pulls at the pieces beside it, so they go soon after
    if (S.bY1[j] - S.bY0[j] < 4) return
    var mid = Math.floor((S.bY0[j] + S.bY1[j]) / 2) * gw
    for (k = 0; k < 2; k++) {
      var nc = k ? S.bX1[j] + 1 : S.bX0[j] - 1, o = nc >= 0 && nc < gw ? S.map[mid + nc] - 1 : -1
      if (o >= 0 && S.bSt[o] === 0) S.bM[o] += S.bCap[o] * 0.3
    }
  }

  function drip(x, y, skip, delay, silt) {
    var list = s.drips
    for (var i = 0; i < list.length; i++) {
      var d = list[i]
      if (d.on) continue
      d.on = true; d.x = x; d.y = y; d.vy = -delay * 900; d.row = Math.floor(y / s.cellY); d.skip = skip; d.silt = silt
      d.item.visible = delay <= 0
      return
    }
    if (silt > 0) settle(x, silt)
  }

  function plankton(x, y) {
    var list = s.plank
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (p.on) continue
      p.on = true; p.x = x; p.y = y; p.born = clock
      p.item.visible = true; p.item.opacity = 0.75
      return
    }
  }

  // A mote of washed-off ink, sinking; it adds m to the sand where it lands.
  function mote(x, y, m) {
    var list = s.silt
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (p.on) continue
      p.on = true; p.x = x; p.y = y; p.m = m; p.v = 34 + Math.random() * 30
      p.item.visible = true
      return
    }
    settle(x, m)
  }

  function bubble(x, y) {
    var list = s.bub
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (p.on) continue
      p.on = true; p.x = x; p.y = y; p.v = 40 + Math.random() * 40; p.ph = Math.random() * 6.28
      var d = 3 + Math.random() * 4
      p.item.width = d; p.item.height = d; p.item.visible = true
      return
    }
  }

  function splash(x, y, n) {
    var list = s.spray
    for (var i = 0; i < list.length && n > 0; i++) {
      var p = list[i]
      if (p.on) continue
      p.on = true; p.x = x; p.y = y; p.vx = (Math.random() - 0.5) * 120; p.vy = -50 - Math.random() * 100; p.life = 0.4
      p.item.visible = true
      n--
    }
  }

  function ripple(x, hgt) {
    var S = s, v = Qt.vector4d(x, clock, hgt, 0)
    S.ripI = (S.ripI + 1) % 6
    if (S.ripI === 0) r0 = v
    else if (S.ripI === 1) r1 = v
    else if (S.ripI === 2) r2 = v
    else if (S.ripI === 3) r3 = v
    else if (S.ripI === 4) r4 = v
    else r5 = v
  }

  // The water has reached section j: it becomes part of the tank.
  function flood(j) {
    var S = s, cell = S.cell, cellY = S.cellY
    S.bFlood[j] = 1
    var w = S.bX1[j] - S.bX0[j] + 1, k
    var x0 = S.bX0[j] * cell, x1 = (S.bX1[j] + 1) * cell, y0 = S.bY0[j] * cellY, y1 = (S.bY1[j] + 1) * cellY
    if (S.bPlat[j]) {
      // a rock ledge, a little bigger than what stood there
      if (S.bSt[j] === 0) S.fades.push({ j: j, n: 9 })
      S.bSt[j] = 1
      var L = { xa: x0 - 5, xb: x1 + 5, y: y0 - 3, yb: Math.max(y1 + 4, y0 + 15), born: clock, seed: j * 7919 + 13 }
      S.ledges.push(L)
      S.rockDirty = true
      var tufts = clamp(Math.round(w / 14), 1, 4)
      for (k = 0; k < tufts && S.algae.length < 90; k++)
        S.algae.push({ x: L.xa + 8 + Math.random() * Math.max(1, L.xb - L.xa - 16), y: L.y, amt: 1, born: clock })
      if (w >= 14 && S.kelp.length < 70 * S.weedy && Math.random() < 0.55 * S.weedy)
        S.kelp.push({ x: L.xa + 10 + Math.random() * Math.max(1, L.xb - L.xa - 20), y: L.y + 2, floor: false,
          h: 35 + Math.random() * 70, ph: Math.random() * 6.28, born: clock })
      return
    }
    if (S.bSt[j] === 0) {
      // still there when the water came: it dissolves, and sinks as silt
      S.bSt[j] = 2
      S.fades.push({ j: j, n: 14 })
      var n = clamp(Math.round(w / 5), 1, 4)
      for (k = 0; k < n; k++) mote(x0 + (k + Math.random()) * (x1 - x0) / n, y1, S.bSilt[j] / n)
      S.bSilt[j] = 0
      if (Math.random() < 0.5) plankton((x0 + x1) / 2, (y0 + y1) / 2)
    }
    // the floor below it is fed
    if (w >= 8 && S.kelp.length < 70 * S.weedy && Math.random() < 0.3 * S.weedy)
      S.kelp.push({ x: x0 + Math.random() * (x1 - x0), y: 0, floor: true, h: 50 + Math.random() * 130, ph: Math.random() * 6.28, born: clock })
  }

  // ---- fish ------------------------------------------------------------
  function addFish(sp, len, x, y) {
    var f = { sp: sp, len: len, x: x, y: y, vx: 0, vy: 0, dir: Math.random() < 0.5 ? -1 : 1, think: Math.random() * 0.4,
      tx: x, ty: y, wx: x, wy: y, wt: 0, fed: 0, sick: 0, learned: false, dead: false, gone: false, deadAt: 0, rest: -2,
      burst: 0, cool: 0, school: Math.random() < 0.5 ? 0 : 1, hx: -1, hy: -1, prey: null, hidden: false, slow: 0,
      lay: null, hero: -1, own: -1, safe: 0, moved: 0, thru: 0, nest: null, wag: Math.random() * 6, gulp: 0, on: -1, ts: -1,
      item: fishComp.createObject(fishLayer, { kind: sp, len: len }) }
    s.fish.push(f)
    return f
  }

  function census(sp) {
    var n = 0, list = s.fish
    for (var i = 0; i < list.length; i++) if (list[i].sp === sp && !list[i].gone && !list[i].dead && list[i].hero < 0 && list[i].own < 0) n++
    return n
  }

  function speedOf(f) {
    var v = species[f.sp].v
    if (f.sp === 1) v *= 1 - 0.45 * clamp((f.len - 22) / 70, 0, 1)
    if (f.sick > clock) v *= 0.5
    if (f.burst > 0) v *= f.sp === 4 ? 7 : 3
    return v
  }

  // Would a eat b? Hunters (once big enough) and pike eat fish that fit in their
  // mouth, or a sick fish near their own size; never a crab; and never warning
  // colours once they have learned what those mean.
  function canEat(a, b) {
    if (a === b || b.gone || b.dead || a.dead || a.gone || b.sp === 5) return false
    if (a.sp !== 1 && a.sp !== 4) return false
    if (b.safe > clock || (b.own >= 0 && b.own === a.hero)) return false
    if (a.sick > clock || (a.sp === 1 && a.len < 34)) return false
    if (a.learned && species[b.sp].warn) return false
    return b.len * 1.35 < a.len || (b.sick > clock && b.len < a.len * 1.2)
  }

  function die(f) {
    if (f.dead) return
    f.dead = true; f.deadAt = clock; f.prey = null; f.rest = -2
    f.item.dead = true
    if (f.hero >= 0) lost(f)
  }

  // A player's fish is gone: another comes in 3 seconds, and its shell shuts off.
  function lost(f) {
    var P = s.players[f.hero]
    P.fish = null; P.at = clock + 3
    if (f.nest) { s.shells.splice(s.shells.indexOf(f.nest), 1); f.nest.item.destroy(); f.nest = null }
    f.hero = -1
  }

  // Full grown: a shell opens for it, some way off, on a ledge if there is one.
  function openShell(f) {
    var S = s, best = null, bv = -1, i, k
    for (k = 0; k < 24; k++) {
      var L = S.ledges.length ? S.ledges[Math.floor(Math.random() * S.ledges.length)] : null, x, y
      if (L && !L.hole && L.xb - L.xa > 70 && L.y > waterY + 80 && k < 18) { x = L.xa + 32 + Math.random() * (L.xb - L.xa - 64); y = L.y }
      else { L = null; x = 60 + Math.random() * (S.W - 120); y = floorY(x) }
      var v = Math.min(1200, Math.abs(x - f.x) + Math.abs(y - f.y)) * (L ? 1 : 0.6) * (0.7 + Math.random() * 0.3)
      for (i = 0; i < S.shells.length; i++) if (Math.abs(S.shells[i].x - x) < 60 && Math.abs(S.shells[i].y - y) < 50) v = 0
      // with room above it to swim up to
      for (i = 0; i < S.ledges.length; i++) { var Lo = S.ledges[i]; if (Lo !== L && x > Lo.xa - 60 && x < Lo.xb + 60 && Lo.yb > y - 110 && Lo.y < y) v = 0 }
      if (v > bv) { bv = v; best = { x: x, y: y, floor: !L, hero: f.hero, done: false } }
    }
    best.item = shellComp.createObject(shellLayer, { x: best.x, y: best.y, tone: heroTones[f.hero] })
    S.shells.push(best)
    f.nest = best; f.item.full = true
  }
  function leavePearl(f) {
    var S = s, h = f.hero, N = f.nest, i, mine = 0, young = 0
    N.done = true; N.item.done = true; f.nest = null; f.item.full = false
    S.pearls++
    for (i = S.shells.length - 1; i >= 0; i--)
      if (S.shells[i].hero === h && S.shells[i].done && ++mine > 8) { S.shells[i].item.destroy(); S.shells.splice(i, 1) }
    for (i = 0; i < 14; i++) bubble(N.x + (Math.random() - 0.5) * 50, N.y - 10 - Math.random() * 30)
    f.len = 34; f.fed = 0; f.safe = clock + 3; f.gulp = 0.3
    for (i = 0; i < S.fish.length; i++) if (S.fish[i].own === h && !S.fish[i].gone && !S.fish[i].dead) young++
    for (i = 0; i < 2 && young < 5; i++, young++) {
      var y = addFish(0, 14, N.x + (i - 0.5) * 24, N.y - 22)
      y.own = h; y.safe = clock + 3; y.item.tint = heroTones[h]
    }
  }

  function eatFish(a, b) {
    var S = s
    b.gone = true
    if (b.hero >= 0) lost(b)
    a.prey = null
    a.gulp = 0.3
    S.eaten++
    for (var k = 0; k < 3; k++) bubble(b.x + (Math.random() - 0.5) * 10, b.y + (Math.random() - 0.5) * 8)
    if (b.sp === 2) {
      // poison: sick for a while, smaller for good, and a lesson learned
      S.poisoned++
      a.sick = clock + 14
      a.learned = true
      a.len = Math.max(16, a.len * 0.85)
      if (Math.random() < 0.15) die(a)
    } else {
      a.len = Math.min(species[a.sp].max, Math.sqrt(a.len * a.len + b.len * b.len * (a.hero >= 0 ? 1.3 : 0.45)))
      a.fed += 1
    }
  }

  // A charge at b. Into a school it mostly misses.
  function strike(a, b) {
    var S = s
    if (b.hero >= 0) {
      // one of its young goes instead
      for (var q = 0; q < S.fish.length; q++) {
        var yf = S.fish[q]
        if (yf.own !== b.hero || yf.gone || yf.dead) continue
        S.saved++
        eatFish(a, yf)
        b.safe = clock + 2.5; a.slow = 1.5; a.think = 1.5
        return
      }
    }
    if (b.sp === 0) {
      var mates = 0
      for (var i = 0; i < S.fish.length; i++) {
        var o = S.fish[i]
        if (o !== b && o.sp === 0 && !o.gone && !o.dead && Math.abs(o.x - b.x) < 80 && Math.abs(o.y - b.y) < 80) mates++
      }
      if (mates >= 4 && Math.random() < 0.6) {
        a.prey = null; a.slow = 1; a.think = 1
        b.vx += (b.x >= a.x ? 1 : -1) * 260; b.vy += (Math.random() - 0.5) * 200
        return
      }
    }
    eatFish(a, b)
  }

  function inCover(f) {
    var S = s, i
    for (i = 0; i < S.kelp.length; i++) {
      var k = S.kelp[i], ky = kelpY(k)
      if (Math.abs(f.x - k.x) < 16 && f.y < ky && f.y > ky - k.h) return true
    }
    for (i = 0; i < S.ledges.length; i++) {
      var L = S.ledges[i]
      if (f.x > L.xa && f.x < L.xb && f.y > L.yb && f.y < L.yb + 30) return true
    }
    return false
  }

  // Where the straight line from (x0, y0) to (x1, y1) first enters the box, as
  // a fraction of the way; -1 if it misses.
  function enters(x0, y0, x1, y1, ax, ay, bx, by) {
    var t0 = 0, t1 = 1, dx = x1 - x0, dy = y1 - y0, p, q, r
    for (var e = 0; e < 4; e++) {
      if (e === 0) { p = -dx; q = x0 - ax } else if (e === 1) { p = dx; q = bx - x0 }
      else if (e === 2) { p = -dy; q = y0 - ay } else { p = dy; q = by - y0 }
      if (p === 0) { if (q < 0) return -1 }
      else {
        r = q / p
        if (p < 0) { if (r > t1) return -1; if (r > t0) t0 = r }
        else { if (r < t0) return -1; if (r < t1) t1 = r }
      }
    }
    return t0
  }

  // Rock is solid. If a ledge lies between the fish and where it wants to be,
  // this gives the corner to make for first (in f.gx, f.gy).
  function route(f, pad) {
    var S = s, Ls = S.ledges, best = 2, hitL = null
    f.gx = f.tx; f.gy = f.ty
    for (var i = 0; i < Ls.length; i++) {
      var L = Ls[i]
      var t = enters(f.x, f.y, f.tx, f.ty, L.xa - pad, L.y - pad, L.xb + pad, L.yb + pad)
      if (t >= 0 && t < best) { best = t; hitL = L }
    }
    if (!hitL) return
    var xa = hitL.xa - pad - 10, xb = hitL.xb + pad + 10, over = hitL.y - pad - 8, under = hitL.yb + pad + 8
    if (f.x <= hitL.xa - pad || f.x >= hitL.xb + pad) {
      // beside it: go over or under, whichever the target is nearer
      var up = f.ty < (hitL.y + hitL.yb) / 2
      if (up && over < waterY + f.len * 0.5 + 8) up = false
      if (!up && under > floorY(f.x) - 6) up = true
      f.gy = up ? over : under
      f.gx = f.x < hitL.xa ? hitL.xa - pad : hitL.xb + pad
    } else {
      // above or below it: round the nearer end
      var da = Math.abs(f.x - xa) + Math.abs(f.tx - xa), db = Math.abs(f.x - xb) + Math.abs(f.tx - xb)
      var left = da < db
      if (left && xa < 10) left = false
      if (!left && xb > S.W - 10) left = true
      f.gx = left ? xa : xb
      f.gy = f.y < hitL.y ? Math.min(f.y, over) : Math.max(f.y, under)
    }
  }

  // What this fish wants to do next: sets its target (tx, ty) and maybe its prey.
  function think(f) {
    var S = s, list = S.fish, H = S.H, W = S.W, i, o, dx, dy, d2
    var top = waterY + f.len * 0.5 + 8, bot = floorY(f.x) - 5 - f.len * 0.3
    f.prey = null
    f.hidden = f.len < 34 && inCover(f)

    if (f.sp === 5) {
      // crab: to the nearest carcass that has come to rest, else a wander
      // along the floor or up onto a ledge
      var bestD = 1e9
      for (i = 0; i < list.length; i++) {
        o = list[i]
        if (!o.dead || o.gone || o.rest < -1) continue
        var dd = Math.abs(o.x - f.x) + Math.abs(o.y - f.y) * 2
        if (dd < bestD) { bestD = dd; f.prey = o }
      }
      if (f.prey) { f.ts = f.prey.rest; f.tx = f.prey.x }
      else if (clock > f.wt || (f.on === f.ts && Math.abs(f.x - f.tx) < 8)) {
        f.wt = clock + 7 + Math.random() * 9
        if (S.ledges.length && Math.random() < 0.4) {
          f.ts = Math.floor(Math.random() * S.ledges.length)
          var tl = S.ledges[f.ts]
          f.tx = tl.xa + 8 + Math.random() * Math.max(1, tl.xb - tl.xa - 16)
        } else { f.ts = -1; f.tx = 30 + Math.random() * (W - 60) }
      }
      f.think = 0.6
      return
    }

    // who could eat me, close by
    var threat = null, td = 210 * 210
    for (i = 0; i < list.length; i++) {
      o = list[i]
      if (!canEat(o, f)) continue
      dx = o.x - f.x; dy = o.y - f.y; d2 = dx * dx + dy * dy
      if (d2 < td && !(f.hidden && d2 > 50 * 50)) { td = d2; threat = o }
    }
    if (threat) {
      var d = Math.sqrt(td) + 1
      f.tx = f.x - (threat.x - f.x) / d * 170; f.ty = f.y - (threat.y - f.y) / d * 120
      // the small ones make for cover if there is any near
      if (f.len < 34) {
        var kb = 300 * 300
        for (i = 0; i < S.kelp.length; i++) {
          var k = S.kelp[i], ky = kelpY(k)
          if (ky - 20 < top) continue
          dx = k.x - f.x; dy = ky - 25 - f.y; d2 = dx * dx + dy * dy
          if (d2 < kb && (k.x - f.x) * (threat.x - f.x) <= 0) { kb = d2; f.tx = k.x; f.ty = ky - 25 }
        }
        for (i = 0; i < S.ledges.length; i++) {
          var cl = S.ledges[i], cx = clamp(f.x, cl.xa + 8, cl.xb - 8)
          dx = cx - f.x; dy = cl.yb + 14 - f.y; d2 = dx * dx + dy * dy
          if (d2 < kb && (cx - f.x) * (threat.x - f.x) <= 0) { kb = d2; f.tx = cx; f.ty = cl.yb + 14 }
        }
      }
      f.tx = clamp(f.tx, 12, W - 12); f.ty = clamp(f.ty, top, bot)
      f.think = 0.2
      return
    }

    if (f.own >= 0 && S.players[f.own].fish) {
      // a player's young: close behind
      var ma = S.players[f.own].fish
      f.tx = clamp(ma.x - ma.dir * (ma.len * 0.7 + Math.random() * 50), 12, W - 12)
      f.ty = clamp(ma.y + (Math.random() - 0.5) * 60, top, bot)
      f.think = 0.2
      return
    }
    if (f.nest) { f.tx = f.nest.x; f.ty = clamp(f.nest.y - f.len * 0.3 - 8, top, bot); f.think = 0.4; return }

    if (f.sp === 4) {
      // pike: wait in cover, lunge at what comes by
      if (f.hx < 0 || f.hy < top || clock > f.wt) {
        f.wt = clock + 40 + Math.random() * 40
        if (S.ledges.length && Math.random() < 0.5) { var hl = S.ledges[Math.floor(Math.random() * S.ledges.length)]; f.hx = (hl.xa + hl.xb) / 2; f.hy = hl.yb + 16 }
        else if (S.kelp.length) { var hk = S.kelp[Math.floor(Math.random() * S.kelp.length)]; f.hx = hk.x; f.hy = kelpY(hk) - 24 }
        else { f.hx = 60 + Math.random() * (W - 120); f.hy = bot - 10 }
      }
      f.tx = f.hx; f.ty = clamp(f.hy, top, bot)
      if (clock >= f.cool) {
        var pd = 190 * 190
        for (i = 0; i < list.length; i++) {
          o = list[i]
          if (!canEat(f, o) || (o.hidden && o.len < 30)) continue
          dx = o.x - f.x; dy = o.y - f.y; d2 = dx * dx + dy * dy
          if (d2 < pd) { pd = d2; f.prey = o }
        }
        if (f.prey) {
          f.burst = 0.5; f.cool = clock + 4 + Math.random() * 3; f.tx = f.prey.x + f.prey.vx * 0.2; f.ty = f.prey.y
          S.lunges++
        }
      }
      f.think = 0.3
      return
    }

    // something to eat
    var found = false
    if (f.sp === 1 && f.len >= 34 && f.sick <= clock) {
      var hd = 340 * 340
      for (i = 0; i < list.length; i++) {
        o = list[i]
        if (!canEat(f, o)) continue
        dx = o.x - f.x; dy = o.y - f.y; d2 = dx * dx + dy * dy
        if (d2 < hd && !(o.hidden && d2 > 50 * 50)) { hd = d2; f.prey = o }
      }
      if (f.prey) { f.tx = f.prey.x; f.ty = f.prey.y; found = true }
    }
    if (!found && (f.sp !== 1 || f.len < 40)) {
      // eggs that are not its own kind's
      if (f.sp === 0 || f.sp === 1) {
        for (i = 0; i < S.eggs.length && !found; i++) {
          var e = S.eggs[i]
          if (e.sp !== f.sp && Math.abs(e.x - f.x) < 90 && Math.abs(e.y - f.y) < 90) { f.tx = e.x; f.ty = e.y - 4; found = true }
        }
      }
      var best = 170 * 170, pl = S.plank
      for (i = 0; i < pl.length && !found; i++) {
        if (!pl[i].on) continue
        dx = pl[i].x - f.x; dy = pl[i].y - f.y; d2 = dx * dx + dy * dy
        if (d2 < best) { best = d2; f.tx = pl[i].x; f.ty = pl[i].y }
      }
      if (best < 170 * 170) found = true
      if (!found && f.sp !== 1) {
        // weed on the rocks
        best = 220 * 220
        for (i = 0; i < S.algae.length; i++) {
          var al = S.algae[i]
          if (al.amt < 0.15) continue
          dx = al.x - f.x; dy = al.y - 8 - f.y; d2 = dx * dx + dy * dy
          if (d2 < best) { best = d2; f.tx = al.x; f.ty = al.y - 8; found = true }
        }
      }
    }
    if (!found) {
      var need = species[f.sp].eggs
      if (need > 0 && f.fed >= need && S.eggs.length < 40) {
        // well fed: off to a ledge (or the sand) to lay
        if (!f.lay) {
          if (S.ledges.length) {
            var ll = S.ledges[Math.floor(Math.random() * S.ledges.length)]
            f.lay = { x: ll.xa + 8 + Math.random() * Math.max(1, ll.xb - ll.xa - 16), y: ll.y, floor: false }
          } else f.lay = { x: clamp(f.x + (Math.random() - 0.5) * 300, 20, W - 20), y: 0, floor: true }
        }
        if (f.lay.floor) f.lay.y = floorY(f.lay.x)
        f.tx = f.lay.x; f.ty = f.lay.y - 5 - f.len * 0.2
      } else if (f.sp === 0) {
        var sc = S.schools[f.school]
        f.tx = sc.x + (Math.random() - 0.5) * 90; f.ty = sc.y + (Math.random() - 0.5) * 60
      } else {
        if (clock > f.wt || (Math.abs(f.x - f.wx) < 20 && Math.abs(f.y - f.wy) < 20)) {
          f.wt = clock + 3 + Math.random() * 6
          f.wx = 20 + Math.random() * (W - 40); f.wy = top + Math.random() * Math.max(1, bot - top)
        }
        f.tx = f.wx; f.ty = f.wy
      }
    }
    f.tx = clamp(f.tx, 12, W - 12)
    f.ty = Math.max(top, Math.min(f.ty, f.lay ? f.ty : bot))
    f.think = 0.25 + Math.random() * 0.3
  }

  function stepCrab(f, dt) {
    var S = s, Ls = S.ledges, it = f.item, v = speedOf(f), half = f.len * 0.22
    if (f.on >= Ls.length) f.on = -1
    if (f.ts >= Ls.length) f.ts = -1
    f.think -= dt
    if (f.think <= 0) think(f)
    var tx = f.tx
    if (f.ts >= 0) tx = clamp(tx, Ls[f.ts].xa + 6, Ls[f.ts].xb - 6)
    tx = clamp(tx, 14, S.W - 14)
    var moved = 0
    if (f.on === f.ts) {
      // along its own ground
      var dx = tx - f.x
      moved = clamp(dx, -v * dt, v * dt)
      f.x += moved
      f.y = (f.on < 0 ? floorY(f.x) : Ls[f.on].y) - half
    } else {
      // climbing across to other ground
      var ty = (f.ts < 0 ? floorY(tx) : Ls[f.ts].y) - half
      var ex = tx - f.x, ey = ty - f.y, dist = Math.sqrt(ex * ex + ey * ey)
      if (dist < 4) f.on = f.ts
      else { moved = ex / dist * v * 0.8 * dt; f.x += moved; f.y += ey / dist * v * 0.8 * dt }
    }
    if (f.y < waterY + 10) f.y = waterY + 10
    var o = f.prey
    if (o) {
      if (o.gone) f.prey = null
      else if (Math.abs(o.x - f.x) < f.len * 0.5 + 4 && Math.abs(o.y - f.y) < f.len * 0.5 + 6) {
        o.gone = true; f.prey = null; f.len = Math.min(species[5].max, f.len + 1.5)
        bubble(f.x, f.y - 6)
      }
    }
    f.wag += dt * (2 + Math.abs(moved) / Math.max(dt, 0.001) * 0.2)
    it.x = f.x; it.y = f.y; it.len = f.len; it.wag = f.wag
  }

  function stepFish(dt) {
    var S = s, list = S.fish, H = S.H, W = S.W, Ls = S.ledges, i, j, o
    var steer = clock - S.pointerAt < 4
    for (i = 0; i < S.schools.length; i++) {
      var sc = S.schools[i]
      if (clock > sc.at) { sc.at = clock + 4 + Math.random() * 6; sc.tx = 60 + Math.random() * (W - 120); sc.ty = waterY + 30 + Math.random() * Math.max(1, H - waterY - 80) }
      sc.ty = clamp(sc.ty, waterY + 20, H - 40)
      sc.x += (sc.tx - sc.x) * Math.min(1, dt * 0.5); sc.y += (sc.ty - sc.y) * Math.min(1, dt * 0.5)
    }
    for (i = 0; i < list.length; i++) {
      var f = list[i]
      if (f.gone) continue
      var it = f.item
      if (f.dead) {
        // belly up, down to a ledge or the floor, and in time it is gone
        if (f.rest < -1) {
          var ny = f.y + 28 * dt
          for (j = 0; j < Ls.length; j++)
            if (f.x > Ls[j].xa && f.x < Ls[j].xb && f.y <= Ls[j].y - 4 && ny > Ls[j].y - 4) { f.rest = j; ny = Ls[j].y - 4 }
          if (f.rest < -1 && ny >= floorY(f.x) - 4) f.rest = -1
          f.y = ny
        }
        if (f.rest === -1) f.y = floorY(f.x) - 4
        if (clock - f.deadAt > 80) f.gone = true
        it.x = f.x; it.y = f.y; it.tilt = 0
        continue
      }
      if (f.sp === 5) { stepCrab(f, dt); continue }
      var top = waterY + f.len * 0.5 + 8, bot = floorY(f.x) - 5 - f.len * 0.3
      var pad = Math.min(f.len * 0.2 + 3, f.hero >= 0 ? 12 : 99)
      if (f.burst > 0) {
        f.burst -= dt
        if (Math.random() < dt * 14) bubble(f.x - f.dir * f.len * 0.5, f.y)
      }
      if (f.slow > 0) f.slow -= dt
      if (f.gulp > 0) f.gulp -= dt
      var P = f.hero >= 0 ? S.players[f.hero] : null, driven = false
      if (P) {
        if (f.hero === 0 && steer) { f.tx = clamp(S.px, 12, W - 12); f.ty = clamp(S.py, top, bot); driven = true }
        else if (f.hero > 0 && (P.l || P.r || P.u || P.d)) {
          f.tx = clamp(f.x + ((P.r ? 1 : 0) - (P.l ? 1 : 0)) * 220, 12, W - 12)
          f.ty = clamp(f.y + ((P.d ? 1 : 0) - (P.u ? 1 : 0)) * 220, top, bot)
          driven = true
        } else if (f.hero > 0 && clock - P.keyAt < 4) { f.tx = f.x; f.ty = clamp(f.y, top, bot); driven = true }
      }
      if (driven) {
        // a player eats whatever it can on contact
        f.prey = null
        for (j = 0; j < list.length; j++) {
          o = list[j]
          if (canEat(f, o) && Math.abs(o.x - f.x) < f.len * 0.5 && Math.abs(o.y - f.y) < f.len * 0.4) { strike(f, o); break }
        }
      } else {
        f.think -= dt
        if (f.think <= 0) think(f)
      }
      if (driven) for (j = 0; j < Ls.length; j++) {
        // pointing at rock means the side of it that is nearer
        var Lt = Ls[j]
        if (f.tx > Lt.xa - pad && f.tx < Lt.xb + pad && f.ty > Lt.y - pad && f.ty < Lt.yb + pad)
          f.ty = f.ty < (Lt.y + Lt.yb) / 2 ? Lt.y - pad - 1 : Lt.yb + pad + 1
      }
      // Wedged between two ledges: after a moment it slips by behind the rock.
      if (Math.abs(f.vx) + Math.abs(f.vy) > 25 || Math.abs(f.tx - f.x) + Math.abs(f.ty - f.y) < 70) f.moved = clock
      else if (clock - f.moved > 0.6) { f.thru = clock + 1.4; f.moved = clock }
      if (Ls.length && f.thru < clock) route(f, pad)
      else { f.gx = f.tx; f.gy = f.ty }
      var dx = f.gx - f.x, dy = f.gy - f.y, dist = Math.sqrt(dx * dx + dy * dy)
      var tdx = f.tx - f.x, tdy = f.ty - f.y, tdist = Math.sqrt(tdx * tdx + tdy * tdy)
      var v = speedOf(f) * (driven ? 1.3 : f.own >= 0 && tdist > 60 ? 1.8 : 1) * (f.slow > 0 ? 0.3 : 1) * (tdist < 14 ? tdist / 14 : 1)
      var k = Math.min(1, dt * (f.burst > 0 ? 10 : driven ? 6 : 3))
      if (dist > 0.5) { f.vx += (dx / dist * v - f.vx) * k; f.vy += (dy / dist * v - f.vy) * k }
      else { f.vx *= 1 - k; f.vy *= 1 - k }
      f.x = clamp(f.x + f.vx * dt, 8, W - 8)
      f.y += f.vy * dt
      // rock is solid: out by the shortest way
      if (f.thru < clock) for (j = 0; j < Ls.length; j++) {
        var L = Ls[j]
        if (f.x <= L.xa - pad || f.x >= L.xb + pad || f.y <= L.y - pad || f.y >= L.yb + pad) continue
        var pl = f.x - (L.xa - pad), pr = L.xb + pad - f.x, pu = f.y - (L.y - pad), pdn = L.yb + pad - f.y
        if (L.y - pad < top) pu = 1e9
        var m = Math.min(pl, pr, pu, pdn)
        if (m === pu) { f.y = L.y - pad; if (f.vy > 0) f.vy = 0 }
        else if (m === pdn) { f.y = L.yb + pad; if (f.vy < 0) f.vy = 0 }
        else if (m === pl) { f.x = L.xa - pad; if (f.vx > 0) f.vx = 0 }
        else { f.x = L.xb + pad; if (f.vx < 0) f.vx = 0 }
      }
      bot = floorY(f.x) - 5 - f.len * 0.3
      f.y = clamp(f.y, Math.min(top, bot), bot)
      if (f.vx > 10) f.dir = 1
      else if (f.vx < -10) f.dir = -1

      // contact
      if (f.prey && !driven) {
        o = f.prey
        if (o.gone) f.prey = null
        else if (Math.abs(o.x - f.x) < f.len * 0.45 + 4 && Math.abs(o.y - f.y) < f.len * 0.35 + 4) strike(f, o)
      }
      if (f.sp !== 4 && (f.sp !== 1 || f.len < 40 || driven)) {
        var pk = S.plank, reach = f.len * 0.4 + 5
        for (j = 0; j < pk.length; j++) {
          var p = pk[j]
          if (p.on && Math.abs(p.x - f.x) < reach && Math.abs(p.y - f.y) < reach) {
            p.on = false; p.item.visible = false
            f.fed += 1
            f.len = Math.max(f.len, Math.min(f.hero >= 0 ? 52 : f.sp === 1 ? 36 : species[f.sp].max, f.len + (f.hero >= 0 ? 0.6 : 0.3)))
          }
        }
        if (f.sp !== 1) {
          for (j = 0; j < S.algae.length; j++) {
            var al = S.algae[j]
            if (al.amt > 0.15 && Math.abs(al.x - f.x) < 14 && Math.abs(al.y - 8 - f.y) < 14) { al.amt -= dt * 0.2; f.fed += dt * 0.6 }
          }
        }
        if (f.sp === 0 || f.sp === 1) {
          for (j = S.eggs.length - 1; j >= 0; j--) {
            var e = S.eggs[j]
            if (e.sp !== f.sp && Math.abs(e.x - f.x) < 10 && Math.abs(e.y - f.y) < 12) { S.eggs.splice(j, 1); f.fed += 0.5 }
          }
        }
      }
      if (f.hero >= 0) {
        if (f.nest) {
          if (f.nest.floor) f.nest.y = floorY(f.nest.x)
          if (Math.abs(f.x - f.nest.x) < f.len * 0.4 + 16 && Math.abs(f.y - f.nest.y) < f.len * 0.4 + 28) leavePearl(f)
        } else if (f.len >= fullLen) openShell(f)
      }
      // laying
      if (f.lay && !driven && Math.abs(f.x - f.lay.x) < 12 && Math.abs(f.y - f.ty) < 14) {
        var n = 3 + Math.floor(Math.random() * 2)
        for (j = 0; j < n; j++) S.eggs.push({ x: f.lay.x + (j - n / 2) * 5, y: f.lay.y - 2, sp: f.sp, hatch: clock + 16 + Math.random() * 12 })
        f.fed = 0; f.lay = null
      }

      f.wag += dt * (5 + Math.sqrt(f.vx * f.vx + f.vy * f.vy) * 0.06)
      it.x = f.x; it.y = f.y
      it.len = f.len * (1 + Math.max(0, f.gulp) * 0.7)
      it.dir = f.dir
      it.wag = f.wag
      it.pale = f.sick > clock ? 1 : 0
      it.tilt = clamp(f.vy / (Math.abs(f.vx) + 60) * 28, -28, 28)
      it.opacity = f.hidden ? 0.6 : 1
    }

    for (i = 0; i < S.shells.length; i++) {
      var sh = S.shells[i]
      if (sh.floor) sh.y = floorY(sh.x)
      sh.item.y = sh.y + 2
      if (!sh.done) sh.item.pulse = 0.5 + 0.5 * Math.sin(clock * 4)
    }
    // the dots: only near a player who is playing
    if (clock - S.pipAt > 0.15) {
      S.pipAt = clock
      for (i = 0; i < list.length; i++) {
        o = list[i]
        var mark = "", near = 330 * 330
        if (!o.gone && !o.dead && o.hero < 0 && o.own < 0) for (j = 0; j < 3; j++) {
          var hf = S.players[j].fish
          if (!hf || hf.dead || clock - (j ? S.players[j].keyAt : S.pointerAt) > 6) continue
          var hx2 = o.x - hf.x, hy2 = o.y - hf.y, hd2 = hx2 * hx2 + hy2 * hy2
          if (hd2 > near) continue
          near = hd2
          mark = canEat(o, hf) ? "#ff4b3e" : canEat(hf, o) ? (o.sp === 2 ? "#ffb52e" : heroTones[j]) : ""
        }
        o.item.pip = mark
      }
    }

    // eggs hatch
    for (i = S.eggs.length - 1; i >= 0; i--) {
      var g = S.eggs[i]
      if (clock < g.hatch) continue
      S.eggs.splice(i, 1)
      if (census(g.sp) < species[g.sp].cap * S.room && g.y > waterY) addFish(g.sp, species[g.sp].len0 * 0.75, g.x, g.y - 8)
    }

    // the eaten and the long dead leave
    for (i = list.length - 1; i >= 0; i--) {
      if (!list[i].gone) continue
      var x = list[i]
      x.item.visible = false
      x.item.destroy()
      list.splice(i, 1)
    }
  }

  // ---- players ---------------------------------------------------------
  function pointerMove(x, y) { var S = s; if (!S) return; S.px = x; S.py = y; S.pointerAt = clock }
  function pointerGone() {}

  function burst(n) {
    var S = s
    if (!S) return
    var f = S.players[n].fish
    if (f && !f.dead && clock >= f.cool) { f.burst = 0.6; f.cool = clock + 1.2 }
  }

  function press(x, y) { pointerMove(x, y); burst(0) }
  function release(x, y) {}

  // WASD + Space: player 2. Arrows + Enter: player 3. First key brings them in.
  function key(code, down) {
    var S = s
    if (!S) return
    var n = -1, what = ""
    if (code === Qt.Key_A) { n = 1; what = "l" } else if (code === Qt.Key_D) { n = 1; what = "r" }
    else if (code === Qt.Key_W) { n = 1; what = "u" } else if (code === Qt.Key_S) { n = 1; what = "d" }
    else if (code === Qt.Key_Space) { n = 1; what = "b" }
    else if (code === Qt.Key_Left) { n = 2; what = "l" } else if (code === Qt.Key_Right) { n = 2; what = "r" }
    else if (code === Qt.Key_Up) { n = 2; what = "u" } else if (code === Qt.Key_Down) { n = 2; what = "d" }
    else if (code === Qt.Key_Return || code === Qt.Key_Enter) { n = 2; what = "b" }
    if (n < 0) return
    var P = S.players[n]
    P.joined = true
    P.keyAt = clock
    if (what === "b") { if (down) burst(n) }
    else P[what] = down
  }

  // ---- frame -----------------------------------------------------------
  function step(dt) {
    var S = s
    if (!S) return
    var W = S.W, H = S.H, cell = S.cell, cellY = S.cellY, e = app.elapsed, speed = app.speed
    var i, r
    clock += dt

    // a drop or two at first, a drizzle, and only then the downpour
    var ramp = clamp(e * speed / 360, 0, 1)
    ramp = Math.pow(ramp * ramp * (3 - 2 * ramp), 2)
    var target = Math.min(S.drops.length, Math.round(2 + S.drops.length * ramp)), light = 0.85 * (1 - ramp)
    var wind = Math.sin(clock * 0.09) * 50 + Math.sin(clock * 0.31) * 20
    var surface = H - S.L
    // the floor shows itself as the first water gathers
    var gr = clamp((S.L - 6) / 45, 0, 1)
    S.grow = gr * gr * (3 - 2 * gr)

    // How much each drop lifts the water is kept such that the tank fills at
    // the pace above, however much of the rain the screen's content catches.
    S.dropTime += S.active * dt
    S.want += S.needRise * (S.active / S.count) * dt * app.warp
    if (S.landed > 200 && S.dropTime > 0) {
      var per = S.needRise / (S.landed / S.dropTime * S.count)
      S.rise = per * clamp(1 + (S.want - S.L) / 25, 0.2, 5)
    }

    var drops = S.drops, map = S.map, bSt = S.bSt, full = S.L >= S.top * H
    // (once the veil is closing drops land anywhere in the box, or they would go on
    // tracing the letters of what it hides)
    var ink = app.veil < 0.5 ? S.ink : null
    // and as it shuts, more and more fall through: there is nothing left to land on
    var through = clamp((app.veil - 0.7) / 0.3, 0, 1)
    for (i = 0; i < drops.length; i++) {
      var d = drops[i]
      if (!d.on) {
        if (S.active < target && Math.random() < 0.1) {
          d.on = true; S.active++; d.item.visible = true
          spawn(d, wind, light)
        }
        continue
      }
      d.y += d.vy * dt
      d.x += wind * d.z * dt
      if (d.x < 0) d.x += W
      else if (d.x >= W) d.x -= W
      var tip = d.y + d.len, gone = false
      var cx = Math.floor(d.x / cell)
      if (cx >= gw) cx = gw - 1
      var cy = Math.min(gh - 1, Math.floor(Math.min(tip, surface) / cellY))
      // every row it passed this frame, down to the surface
      for (r = Math.max(0, d.cy + 1); r <= cy && !gone; r++) {
        var id = map[r * gw + cx]
        if (!id || id === d.skip) continue
        if (through > 0 && Math.random() < through) { d.skip = id; continue }
        if (d.aim && id !== d.aim) continue
        if (ink && !ink[r * gw + cx]) continue      // between the letters: on down
        if (!d.aim && S.bPass[id - 1] > 0 && Math.random() < S.bPass[id - 1]) { d.skip = id; continue }
        // a broad patch is hit all over its face, not just along the top
        var tall = S.bY1[id - 1] - S.bY0[id - 1] > 3
        if (tall && bSt[id - 1] === 0 && Math.random() > 0.25) continue
        if (bSt[id - 1] === 0 && (tall || d.aim || Math.random() < 0.6)) {
          hit(id - 1, d.x, r, S.wetV * app.warp, 1.5)
          if (Math.random() < 0.35) splash(d.x, r * cellY, 1)
          gone = true
        } else d.skip = id
      }
      d.cy = cy
      if (!gone && tip >= surface) {
        // into the water
        gone = true
        S.landed++
        if (!full) S.L += S.rise * app.warp
        if (clock - S.ripAt > 0.16) { S.ripAt = clock; ripple(d.x, Math.random() < 0.08 ? 7 : 2 + Math.random() * 3) }
        if (Math.random() < 0.2) splash(d.x, surface, 1)
        if (Math.random() < 0.012 * S.food && S.L > 30) plankton(d.x, surface + 6)
      }
      if (gone) {
        if (S.active > target) { d.on = false; S.active--; d.item.visible = false }
        else spawn(d, wind, light)
        continue
      }
      d.item.x = d.x
      d.item.y = d.y
    }
    waterY = H - S.L

    // beads trickling down through the writing
    for (i = 0; i < S.beads.length; i++) {
      var b = S.beads[i]
      if (!b.on) continue
      if (b.hold > 0) { b.hold -= dt; b.item.x = b.x - 1.5; b.item.y = b.y - 3; continue }
      var step2 = b.v * dt
      b.y += step2; b.left -= step2
      b.ph += dt * 5
      b.x += Math.sin(b.ph) * 6 * dt
      var brow = Math.floor(b.y / cellY), bcol = clamp(Math.floor(b.x / cell), 0, gw - 1), over = false
      if (b.y >= surface || brow >= gh) over = true
      else if (brow !== b.row) {
        b.row = brow
        if (map[brow * gw + bcol] !== b.j + 1 || bSt[b.j] !== 0) {
          // off the bottom of it: a drip
          drip(b.x, b.y, b.j + 1, 0, 0)
          over = true
        } else {
          // it catches on a letter for a moment, and takes some of its ink on down
          if (ink && ink[brow * gw + bcol]) {
            if (b.ink < 0.5 && Math.random() < 0.6) b.hold = (0.3 + Math.random() * 1.4) * (1 - 0.7 * ramp)
            b.ink = 1
          } else b.ink *= 0.75
          S.ops.push(0, b.x / cell, brow + 0.5, 0.9, Math.min(1, S.wetA * 1.5 + (b.ink < 1 ? 0.08 * b.ink : 0)))
          S.wetAt = clock
          S.bM[b.j] += S.wetV * 0.3 * app.warp
          if (S.bM[b.j] >= S.bCap[b.j]) { washOff(b.j); over = true }
        }
      }
      if (b.left <= 0) over = true
      if (over) { b.on = false; b.item.visible = false; continue }
      b.item.x = b.x - 1.5
      b.item.y = b.y - 3
    }

    // drips, falling free
    for (i = 0; i < S.drips.length; i++) {
      var q = S.drips[i]
      if (!q.on) continue
      q.vy += 900 * dt
      if (q.vy <= 0) continue
      q.item.visible = true
      q.y += q.vy * dt
      var done = false
      if (q.y >= surface) {
        done = true
        if (q.silt > 0) { if (S.L > 30) mote(q.x, surface + 3, q.silt); else settle(q.x, q.silt) }
        if (S.L > 30 && Math.random() < 0.4 * S.food) plankton(q.x + 5, surface + 8)
        ripple(q.x, 3)
        splash(q.x, surface, 1)
      } else {
        var row = Math.floor(q.y / cellY), col = clamp(Math.floor(q.x / cell), 0, gw - 1)
        for (r = Math.max(0, q.row + 1); r <= row && r < gh && !done; r++) {
          var qid = map[r * gw + col]
          if (!qid || qid === q.skip) continue
          if (bSt[qid - 1] === 0 && Math.random() < 0.5) {
            // lands on what is below, and what it carried goes with that
            S.bSilt[qid - 1] += q.silt
            hit(qid - 1, q.x, r, 0.5, 2.0)
            done = true
          } else q.skip = qid
        }
        q.row = row
      }
      if (done) { q.on = false; q.item.visible = false; continue }
      q.item.x = q.x - 2
      q.item.y = q.y
    }

    for (i = 0; i < S.spray.length; i++) {
      var sp = S.spray[i]
      if (!sp.on) continue
      sp.life -= dt
      sp.vy += 700 * dt
      sp.x += sp.vx * dt; sp.y += sp.vy * dt
      if (sp.life <= 0) { sp.on = false; sp.item.visible = false; continue }
      sp.item.x = sp.x; sp.item.y = sp.y
    }

    // plankton drifts down, slowly
    for (i = 0; i < S.plank.length; i++) {
      var p = S.plank[i]
      if (!p.on) continue
      p.ph += dt
      p.x = clamp(p.x + Math.sin(p.ph * 0.9) * 8 * dt, 4, W - 4)
      p.y = clamp(p.y + 7 * dt, waterY + 4, floorY(p.x) - 3)
      if (clock - p.born > 90) { p.on = false; p.item.visible = false; continue }
      p.item.x = p.x; p.item.y = p.y
    }

    // silt sinks and settles
    for (i = 0; i < S.silt.length; i++) {
      var m = S.silt[i]
      if (!m.on) continue
      m.ph += dt
      m.x = clamp(m.x + Math.sin(m.ph * 1.3) * 10 * dt, 2, W - 2)
      m.y += m.v * dt
      if (m.y < waterY + 2) m.y = waterY + 2
      if (m.y >= floorY(m.x) - 1) { settle(m.x, m.m); m.on = false; m.item.visible = false; continue }
      m.item.x = m.x - 2; m.item.y = m.y - 2
    }

    // bubbles
    for (i = 0; i < S.bub.length; i++) {
      var u = S.bub[i]
      if (!u.on) continue
      u.ph += dt * 4
      u.y -= u.v * dt
      u.x += Math.sin(u.ph) * 14 * dt
      if (u.y <= waterY + 2) { u.on = false; u.item.visible = false; continue }
      u.item.x = u.x; u.item.y = u.y
    }
    if (clock - S.bubAt > 0.45 && S.L > 40) {
      S.bubAt = clock
      if (S.kelp.length && Math.random() < 0.5) {
        var bk = S.kelp[Math.floor(Math.random() * S.kelp.length)], by = kelpY(bk)
        if (by > waterY + 20) bubble(bk.x, by - 6)
      } else if (S.ledges.length) {
        var bl = S.ledges[Math.floor(Math.random() * S.ledges.length)]
        bubble(bl.xa + Math.random() * (bl.xb - bl.xa), bl.y)
      } else { var bx = Math.random() * W; bubble(bx, floorY(bx)) }
    }

    // the sand finds its slope
    if (clock - S.relaxAt > 0.3) {
      S.relaxAt = clock
      var sand = S.sand, lim = 1.1
      for (i = 0; i < gw - 1; i++) {
        var df = sand[i] - sand[i + 1]
        if (df > lim) { sand[i] -= (df - lim) * 0.3; sand[i + 1] += (df - lim) * 0.3 }
        else if (df < -lim) { sand[i] -= (df + lim) * 0.3; sand[i + 1] += (df + lim) * 0.3 }
      }
      for (i = gw - 1; i > 0; i--) {
        var dg = sand[i] - sand[i - 1]
        if (dg > lim) { sand[i] -= (dg - lim) * 0.3; sand[i - 1] += (dg - lim) * 0.3 }
        else if (dg < -lim) { sand[i] -= (dg + lim) * 0.3; sand[i - 1] += (dg + lim) * 0.3 }
      }
    }

    if (S.fish.length) stepFish(dt)

    if (clock - S.checkAt > 0.5) {
      S.checkAt = clock
      // what the water has reached becomes part of the tank
      for (i = 0; i < S.nb; i++)
        if (!S.bFlood[i] && (S.bY0[i] + S.bY1[i] + 1) * 0.5 * cellY > waterY + 6) flood(i)
      // newcomers swim in while a kind is short; a bigger tank holds more
      S.room = clamp(W * S.L / 700000, 1, 2.5) * S.crowd
      if (clock >= S.arriveAt && S.L > 45) {
        S.arriveAt = clock + 2.5 + Math.random() * 2
        var first = Math.floor(Math.random() * species.length)
        for (var kk = 0; kk < species.length; kk++) {
          var k = (first + kk) % species.length, spec = species[k]
          if (S.kinds.indexOf(spec.name) < 0) continue
          if (census(k) >= Math.max(1, Math.round(spec.min * S.room)) || (k === 4 && S.L < 240) || (k === 1 && S.L < 90)) continue
          var side = Math.random() < 0.5, ax = side ? 10 : W - 10
          var ay = k === 5 ? floorY(ax) - 8 : waterY + 20 + Math.random() * Math.max(1, S.L - 60)
          // minnows come as a little school
          for (var q2 = 0; q2 < (k === 0 ? 4 : 1); q2++) {
            var nf = addFish(k, spec.len0 + Math.random() * (spec.len1 - spec.len0), ax, ay + q2 * 9)
            nf.dir = side ? 1 : -1
            if (k === 0) nf.school = side ? 0 : 1
          }
          break
        }
      }
      if (app.interactive && S.L > 60) {
        for (i = 0; i < 3; i++) {
          var P = S.players[i]
          if (!P.joined || P.fish || clock < P.at) continue
          var from = null
          for (var q3 = 0; q3 < S.shells.length; q3++) if (S.shells[q3].hero === i && S.shells[q3].done) from = S.shells[q3]
          P.fish = from ? addFish(1, 34, from.x, from.y - 24) : addFish(1, 34, W * (0.3 + 0.2 * i), waterY + S.L * 0.45)
          P.fish.safe = clock + 2.5
          P.fish.hero = i
          P.fish.item.hero = heroTones[i]
        }
      }
      if (app.test && clock - S.logAt > 5) {
        S.logAt = clock
        var gone2 = 0, counts = [0, 0, 0, 0, 0, 0], dead = 0, heroes = 0, hi = 0, sum = 0
        for (i = 0; i < S.nb; i++) if (bSt[i] === 2) gone2++
        for (i = 0; i < S.fish.length; i++) { if (S.fish[i].dead) dead++; else if (S.fish[i].hero >= 0) heroes++; else counts[S.fish[i].sp]++ }
        var pk = 0
        for (i = 0; i < S.plank.length; i++) if (S.plank[i].on) pk++
        for (i = 0; i < gw; i++) { sum += S.sand[i]; if (S.sand[i] > hi) hi = S.sand[i] }
        console.log("rain t=" + clock.toFixed(0) + " water=" + S.L.toFixed(0) + "px washed=" + gone2 + " rock=" + S.ledges.length + "/" + S.nb +
          " sand=" + (sum / gw).toFixed(0) + "/" + hi.toFixed(0) + "px kelp=" + S.kelp.length + " weed=" + S.algae.length +
          " plankton=" + pk + " eggs=" + S.eggs.length + " fish m/h/p/mi/pk/c=" + counts.join("/") + " players=" + heroes +
          " dead=" + dead + " eaten=" + S.eaten + " poisoned=" + S.poisoned + " pearls=" + S.pearls + " saved=" + S.saved + " player len=" + S.players.map(function(p) { return p.fish ? Math.round(p.fish.len) + (p.fish.nest ? "*" : "") : "-" }).join("/") + " lunges=" + S.lunges)
      }
    }

    if (clock - S.stateAt >= 0.1) {
      S.stateAt = clock
      // sections running off or dissolving go a little at a time
      for (i = S.fades.length - 1; i >= 0; i--) {
        var fd = S.fades[i]
        var fh = S.bY1[fd.j] - S.bY0[fd.j] + 1
        if (fh > 4) {
          // tall: a row or so at a time, from the top
          if (fd.row === undefined) fd.row = S.bY0[fd.j]
          fd.row += 0.5 + fh / 40
          var end = fd.row > S.bY1[fd.j] + 6
          S.ops.push(4, fd.j, Math.min(fd.row, S.bY1[fd.j] + 1), end ? 1 : 0, 0)
          if (end) S.fades.splice(i, 1)
          continue
        }
        S.ops.push(3, fd.j, 0, 0, 0.22)
        if (--fd.n <= 0) { S.ops.push(3, fd.j, 0, 0, 1); S.fades.splice(i, 1) }
      }
      if (S.ops.length) S.wetAt = clock     // (what runs off with no rain on it counts too)
      var wet = clock - S.wetAt < 5
      if (wet) stateCanvas.requestPaint()
      if (wet || wash.veil !== app.veil) { wash.veil = app.veil; washSrc.scheduleUpdate() }
    }
    if (clock - S.reefAt >= 0.09 && S.grow > 0) { S.reefAt = clock; reefCanvas.requestPaint() }
    if (S.rockDirty && clock - S.rockAt >= 0.15) {
      S.rockAt = clock
      S.rockDirty = false
      for (i = S.ledges.length - 1; i >= 0 && !S.rockDirty; i--) if (clock - S.ledges[i].born < 3.2) S.rockDirty = true
      rockCanvas.requestPaint()
    }
  }

  FrameAnimation {
    running: scene.ready
    onTriggered: scene.step(Math.min(0.05, frameTime))
  }

  Image { id: shotImg; visible: false; cache: false; smooth: true; source: scene.hasShot ? "file://" + scene.info.shot : "" }
  Image { id: fogImg; visible: false; cache: false; smooth: true; source: scene.hasShot ? "file://" + scene.info.fog : "" }
  Image { id: plainImg; visible: false; cache: false; smooth: true; source: scene.hasShot ? "file://" + scene.info.backdrop : "" }

  Canvas {
    id: stateCanvas
    width: scene.gw
    height: scene.gh
    property bool wiped: false
    onImageLoaded: requestPaint()
    onPaint: {
      var ctx = getContext("2d"), S = scene.s
      if (!S) return
      if (!wiped && scene.hasShot) {
        // a canvas loads pictures for itself; what has landed so far waits in S.ops
        var a = "" + shotImg.source, b = "" + plainImg.source
        if (!isImageLoaded(a) && !isImageError(a)) { loadImage(a); return }
        if (!isImageLoaded(b) && !isImageError(b)) { loadImage(b); return }
        if (isImageLoaded(a) && isImageLoaded(b)) scene.findInk(ctx)
        unloadImage(a); unloadImage(b)
      }
      if (!wiped) { ctx.fillStyle = "#000000"; ctx.fillRect(0, 0, width, height); wiped = true }
      // the water lying on things (blue) dries a little each time
      ctx.globalCompositeOperation = "qt-multiply"
      ctx.fillStyle = "#ffffd8"
      ctx.fillRect(0, 0, width, height)
      // ops, five numbers each: 0 a wet spot (x, y, r, strength); 3 section j
      // a step further gone (j, -, -, how much); 4 section j gone down to a row
      // (j, row, 1 if that is the last of it)
      var ops = S.ops
      for (var k = 0; k < ops.length; k += 5) {
        if (ops[k] === 0) {
          var x = ops[k + 1], y = ops[k + 2], r = ops[k + 3], str = ops[k + 4]
          ctx.globalCompositeOperation = "lighter"
          ctx.fillStyle = "rgba(255,0,0," + (str * 0.5).toFixed(3) + ")"
          ctx.beginPath(); ctx.arc(x, y, r, 0, 6.2832); ctx.fill()
          ctx.fillStyle = "rgba(255,0,0," + Math.min(1, str).toFixed(3) + ")"
          ctx.beginPath(); ctx.arc(x, y, r * 0.5, 0, 6.2832); ctx.fill()
          ctx.fillStyle = "rgba(0,0,255,0.2)"
          ctx.beginPath(); ctx.arc(x, y, r * 0.8, 0, 6.2832); ctx.fill()
          ctx.beginPath(); ctx.arc(x, y, r * 0.55, 0, 6.2832); ctx.fill()
          ctx.beginPath(); ctx.arc(x, y, r * 0.3, 0, 6.2832); ctx.fill()
          continue
        }
        var j = ops[k + 1], bw = S.bX1[j] - S.bX0[j] + 2
        ctx.globalCompositeOperation = "source-over"
        if (ops[k] === 4) {
          // a tall section goes from the top down, with a ragged, running edge
          var ry = ops[k + 2], last = ops[k + 3] > 0
          ctx.fillStyle = "#00ff00"
          ctx.fillRect(S.bX0[j] - 0.5, S.bY0[j] - 0.5, bw, ry - S.bY0[j] + (last ? 2 : 0.5))
          if (!last) {
            for (var t = 0; t < bw / 3; t++) {
              var tx = S.bX0[j] - 0.5 + Math.random() * (bw - 1), tl = 0.5 + Math.random() * Math.random() * 6
              ctx.fillRect(tx, ry, 0.8 + Math.random() * 1.2, Math.min(tl, S.bY1[j] + 1.5 - ry))
            }
          }
          continue
        }
        ctx.fillStyle = "rgba(0,255,0," + ops[k + 4].toFixed(3) + ")"
        ctx.fillRect(S.bX0[j] - 0.5, S.bY0[j] - 0.5, bw, S.bY1[j] - S.bY0[j] + 2)
      }
      ctx.globalCompositeOperation = "source-over"
      S.ops = []
    }
  }
  ShaderEffectSource { id: stateSrc; sourceItem: stateCanvas; hideSource: true; smooth: true }

  // What the rain has done to the screen; transparent where nothing has changed.
  // It changes only with the state canvas and the veil, so it is kept as a picture
  // and redrawn then (step() asks), not every frame.
  ShaderEffect {
    id: wash
    anchors.fill: parent
    property variant shot: shotImg
    property variant plain: plainImg
    property variant cells: stateSrc
    property variant fog: fogImg
    property real veil: 0
    property vector2d size: Qt.vector2d(width, height)
    property vector2d grid: Qt.vector2d(scene.gw, scene.gh)
    fragmentShader: Qt.resolvedUrl("shaders/wash.frag.qsb")
  }

  // Without a capture there is nothing to blur: plain dark closes in instead.
  Rectangle { anchors.fill: parent; visible: !scene.hasShot; color: "#0a0d12"; opacity: scene.app ? scene.app.veil : 0 }
  // Above the water only what has changed is drawn; the rest is the live screen,
  // until the veil has closed over all of it.
  ShaderEffectSource { id: washSrc; anchors.fill: parent; sourceItem: wash; hideSource: true; live: false; smooth: true; visible: scene.hasShot }

  // The water, from a little above its surface down. It bends the capture and the wash over it.
  ShaderEffect {
    y: Math.max(0, Math.floor(scene.waterY - 40))
    width: parent.width
    height: parent.height - y
    visible: scene.hasShot && scene.waterY < scene.height - 0.5
    property variant src: shotImg
    property variant washed: washSrc
    property real time: scene.clock
    property real level: scene.waterY
    property real from: y
    property real strength: 0.8 + 2.4 * Math.min(1, (scene.height - scene.waterY) / scene.height * 2.5)
    property vector4d r0: scene.r0
    property vector4d r1: scene.r1
    property vector4d r2: scene.r2
    property vector4d r3: scene.r3
    property vector4d r4: scene.r4
    property vector4d r5: scene.r5
    property vector2d size: Qt.vector2d(scene.width, scene.height)
    fragmentShader: Qt.resolvedUrl("shaders/water.frag.qsb")
  }
  // Without a capture, plain tinted water.
  Rectangle {
    visible: !scene.hasShot
    y: scene.waterY
    width: parent.width
    height: parent.height - y
    gradient: Gradient {
      GradientStop { position: 0; color: Qt.rgba(0.08, 0.36, 0.44, 0.55) }
      GradientStop { position: 1; color: Qt.rgba(0.01, 0.07, 0.17, 0.85) }
    }
  }

  // rock ledges, at half resolution; redrawn only when one is new
  Canvas {
    id: rockCanvas
    width: Math.ceil(scene.width / 2)
    height: Math.ceil(scene.height / 2)
    scale: 2
    transformOrigin: Item.TopLeft
    onPaint: {
      var ctx = getContext("2d"), S = scene.s
      ctx.clearRect(0, 0, width, height)
      if (!S) return
      var t = scene.clock, corals = ["#c8605c", "#d9a441", "#5aa07a", "#b06aa8"]
      for (var i = 0; i < S.ledges.length; i++) {
        var L = S.ledges[i], seed = L.seed
        if (L.hole) continue
        var rnd = function() { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 }
        var xa = L.xa / 2, xb = L.xb / 2, y = L.y / 2, yb = L.yb / 2, w = xb - xa, h = yb - y
        ctx.globalAlpha = scene.clamp((t - L.born) / 3, 0, 1)
        // a lumpy slab: humps along the top, a rougher, shallower underside
        var n = Math.max(2, Math.round(w / 14)), k, px, py
        ctx.beginPath()
        ctx.moveTo(xa, y + h * 0.55)
        px = xa; py = y + h * 0.55
        for (k = 1; k <= n; k++) {
          var nx = xa + w * k / n, ny = k === n ? y + h * 0.55 : y + h * 0.12 * rnd()
          ctx.quadraticCurveTo((px + nx) / 2, Math.min(py, ny) - 1.5 - 3 * rnd(), nx, ny)
          px = nx; py = ny
        }
        for (k = n - 1; k >= 0; k--) {
          var mx = xa + w * k / n, my = k === 0 ? y + h * 0.55 : yb - h * 0.25 * rnd()
          ctx.quadraticCurveTo((px + mx) / 2, Math.max(py, my) + 1 + 2.5 * rnd(), mx, my)
          px = mx; py = my
        }
        ctx.closePath()
        var g = ctx.createLinearGradient(0, y - 3, 0, yb + 3)
        g.addColorStop(0, "#7d8a8e"); g.addColorStop(0.4, "#4d5a63"); g.addColorStop(1, "#1e2830")
        ctx.fillStyle = g
        ctx.fill()
        ctx.strokeStyle = "rgba(150,172,180,0.35)"
        ctx.lineWidth = 0.75
        ctx.stroke()
        // pits
        ctx.fillStyle = "rgba(10,14,20,0.35)"
        for (k = 0; k < Math.round(w / 9); k++) {
          ctx.beginPath(); ctx.arc(xa + 3 + rnd() * (w - 6), y + h * (0.3 + 0.4 * rnd()), 0.6 + rnd() * 1.1, 0, 6.2832); ctx.fill()
        }
        // coral along the top
        for (k = 0; k < Math.round(w / 16); k++) {
          var cx = xa + 4 + rnd() * (w - 8), cy = y + h * 0.1, col = corals[Math.floor(rnd() * 4)], arms = 2 + Math.floor(rnd() * 3)
          ctx.strokeStyle = col
          ctx.lineWidth = 1.1
          ctx.lineCap = "round"
          ctx.beginPath()
          for (var a2 = 0; a2 < arms; a2++) {
            var ang = -1.57 + (a2 - (arms - 1) / 2) * 0.55 + (rnd() - 0.5) * 0.3, ln = 2.5 + rnd() * 3.5
            ctx.moveTo(cx, cy)
            ctx.lineTo(cx + Math.cos(ang) * ln, cy + Math.sin(ang) * ln)
          }
          ctx.stroke()
        }
      }
      ctx.globalAlpha = 1
    }
  }

  // sand, kelp, weed and eggs, at half resolution, as high as the tank ever gets
  Canvas {
    id: reefCanvas
    width: Math.ceil(scene.width / 2)
    height: Math.ceil(scene.height * 0.29)
    y: scene.height - height * 2
    scale: 2
    transformOrigin: Item.TopLeft
    onPaint: {
      var ctx = getContext("2d"), S = scene.s
      ctx.clearRect(0, 0, width, height)
      if (!S) return
      ctx.save()
      ctx.translate(0, -y / 2)
      var t = scene.clock, wy = scene.waterY, i, H2 = S.H / 2, cw = S.cell / 2, gwn = scene.gw
      ctx.lineCap = "round"
      // kelp first, so floor kelp is rooted in the sand
      for (var pass = 0; pass < 2; pass++) {
        ctx.strokeStyle = pass ? "#3f9a5c" : "#2a6f45"
        ctx.lineWidth = pass ? 2 : 3
        ctx.beginPath()
        for (i = 0; i < S.kelp.length; i++) {
          var k = S.kelp[i], ky = scene.kelpY(k)
          var hh = Math.min(k.h * scene.clamp((t - k.born) / 25, 0, 1), ky - wy - 12)
          if (hh < 5) continue
          var x0 = k.x + (pass ? 7 : 0), top = hh * (pass ? 0.7 : 1)
          var sway = Math.sin(t * 0.8 + k.ph + pass) * top * 0.2
          ctx.moveTo(x0 / 2, ky / 2)
          ctx.quadraticCurveTo((x0 - sway * 0.4) / 2, (ky - top * 0.55) / 2, (x0 + sway) / 2, (ky - top) / 2)
        }
        ctx.stroke()
      }
      // the sand
      var gr = S.grow, sand = S.sand, hi = 0
      for (i = 0; i < gwn; i += 4) if (sand[i] > hi) hi = sand[i]
      ctx.beginPath()
      ctx.moveTo(0, H2 + 1)
      ctx.lineTo(0, H2 - sand[0] * gr / 2)
      for (i = 0; i < gwn; i++) ctx.lineTo((i + 0.5) * cw, H2 - sand[i] * gr / 2)
      ctx.lineTo(width, H2 - sand[gwn - 1] * gr / 2)
      ctx.lineTo(width, H2 + 1)
      ctx.closePath()
      var g = ctx.createLinearGradient(0, H2 - hi * gr / 2, 0, H2)
      g.addColorStop(0, "#a9a585"); g.addColorStop(0.3, "#77806f"); g.addColorStop(1, "#2a3a40")
      ctx.fillStyle = g
      ctx.fill()
      ctx.strokeStyle = "rgba(214,208,170,0.55)"
      ctx.lineWidth = 0.8
      ctx.beginPath()
      ctx.moveTo(0, H2 - sand[0] * gr / 2)
      for (i = 0; i < gwn; i++) ctx.lineTo((i + 0.5) * cw, H2 - sand[i] * gr / 2)
      ctx.stroke()
      // weed on the rocks
      ctx.strokeStyle = "rgba(96,168,104,0.9)"
      ctx.lineWidth = 0.9
      ctx.beginPath()
      for (i = 0; i < S.algae.length; i++) {
        var al = S.algae[i]
        if (al.amt < 0.15) continue
        var ah = (2 + 4 * al.amt) * scene.clamp((t - al.born) / 12, 0.15, 1), ax = al.x / 2, ay = al.y / 2 + 1
        var sw = Math.sin(t * 1.1 + al.x) * 0.8
        ctx.moveTo(ax - 2, ay); ctx.lineTo(ax - 2.6 + sw, ay - ah * 0.8)
        ctx.moveTo(ax, ay); ctx.lineTo(ax + sw, ay - ah)
        ctx.moveTo(ax + 2, ay); ctx.lineTo(ax + 2.6 + sw, ay - ah * 0.7)
      }
      ctx.stroke()
      for (i = 0; i < S.eggs.length; i++) {
        var e = S.eggs[i]
        ctx.fillStyle = scene.species[e.sp].warn ? "#f2b45a" : "#efe6c0"
        ctx.beginPath(); ctx.arc(e.x / 2, e.y / 2, 1.4, 0, 6.2832); ctx.fill()
      }
      ctx.restore()
    }
  }

  Item { id: shellLayer; anchors.fill: parent }
  Item { id: plankLayer; anchors.fill: parent }
  Item { id: fishLayer; anchors.fill: parent }
  Item { id: bubLayer; anchors.fill: parent }
  Item { id: rainLayer; anchors.fill: parent }

  Component { id: fishComp; Fish {} }
  Component { id: shellComp; Shell {} }
  // (alpha in the colour, not opacity: items of one opacity draw in one call, others one each)
  Component { id: dropComp; Rectangle { antialiasing: true; visible: false } }
  Component { id: dripComp; Rectangle { width: 4; height: 9; radius: 2; color: "#b7c7d8"; opacity: 0.85; visible: false } }
  Component { id: beadComp; Rectangle { width: 3; height: 6; radius: 1.5; color: "#dcecf8"; opacity: 0.5; visible: false } }
  Component { id: plankComp; Rectangle { width: 3; height: 3; radius: 1.5; color: "#c6ecc9"; visible: false } }
  Component { id: siltComp; Rectangle { width: 4; height: 4; radius: 2; color: "#b9b294"; opacity: 0.7; visible: false } }
  Component { id: sprayComp; Rectangle { width: 3; height: 3; radius: 1.5; color: "#d8ecf6"; opacity: 0.75; visible: false } }
  Component { id: bubComp; Rectangle { radius: width / 2; color: "transparent"; border.width: 1; border.color: "#bfe6ee"; opacity: 0.7; visible: false } }
}
