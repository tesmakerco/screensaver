import QtQuick

// Snow, as a level.
//   The launcher reads the screen once and hands over a plan:
//     sections   whatever stands out on screen (words, lines, icons, panels), boxed
//     platforms  one section per slot, tier by tier, close enough to jump between
//   Flakes fall at two depths; either can land on a section (the nearer ones
//   mostly sail past to the ground pile), and nothing changes on screen except
//   where a flake or a falling clump has landed: on the tops of letters and the edges
//   of windows. It starts with a flake or two and takes `quiet` seconds to become a
//   storm; for the first half of that snow only gathers. A section frosts over (its
//   letters turn to snow and snow builds on them), then packs solid. A platform section stays.
//   Any other gives way: it crumbles, comes down as a shower of loose snow onto the sections
//   below, and what was written there is gone. The ground pile only changes where
//   something lands; a slope that gets too steep lets go all at once and slides. The screen opens to this from the bottom up, so bit by
//   bit it stops being the desktop and becomes the level.
//   The game: big six-armed crystals drift down and lie about for a while. They
//   are all a snowball eats. Heavy enough, it becomes a snowman, which also eats
//   snowballs and smaller snowmen. A full-grown snowman (gold star) has 12 seconds to
//   climb (the computer's 6), then plants its flag where it stands and bursts into crystals. The
//   highest flag has the gold top. Landing on somebody's head knocks crystals out
//   of them. A long fall cracks some off; a very long one is a splat. Everyone has
//   one more hop in the air, which also breaks a fall.
//   Players (a coloured cap each): the pointer's snowball (red) heads for the
//   pointer when it moves and jumps on a click; WASD + Space run a second (blue),
//   arrows + Enter a third (green). A keyboard player joins on its first key.
//   W / Up also jump, S / Down drop through a platform. Left alone for a few
//   seconds a player's snowball looks after itself.
// Snow volumes are in grid cells squared; character mass is in px squared.
Item {
  id: scene

  property var app: null
  property var info: null
  property bool ready: false
  property bool waiting: false
  property var s: null
  readonly property string hint: "Eat the big snowflakes  ·  grow into a snowman  ·  plant your flag as high as you can"
  property real clock: 0
  property real dim: 0
  property int gw: 1
  property int gh: 1
  readonly property bool hasShot: !!(info && info.shot && info.backdrop && info.fog)

  // Ground slopes, in cells per column: past `steep` (held over four columns) a
  // slope lets go, and the slide leaves nothing steeper than `rest`.
  readonly property real steep: 0.85
  readonly property real rest: 0.35
  readonly property real grav: 1400
  readonly property var capTones: ["#c2453b", "#3b7fc2", "#4a9c4f"]

  // Seconds from the first flake to the full storm.
  readonly property real quiet: app ? (app.speed > 4 ? 480 / app.speed : 240 / Math.sqrt(app.speed)) : 240
  // above speed 4 it also falls visibly faster
  readonly property real rush: app && app.speed > 4 ? Math.sqrt(app.speed / 4) : 1
  property bool touched: false   // something on the screen has snow on it

  onWidthChanged: if (waiting) begin()
  onHeightChanged: if (waiting) begin()

  // What is set on this vivarium's own page in the applet (vivariums/*/vivarium.json).
  // Standing in for one that broke, those are somebody else's settings: keep to the usual.
  function opt(key, usual) { return app && app.sceneFileName !== undefined && app.sceneFileName !== "Snow.qml" ? usual : app && app.opt ? app.opt(key, usual) : usual }
  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

  function begin() {
    var W = width, H = height
    if (ready) return
    waiting = !(W > 0 && H > 0)
    if (waiting) return
    gw = Math.max(8, info.gw)
    gh = Math.max(8, info.gh)
    var speed = app.speed, cell = W / gw, cellY = H / gh, i
    var S = {
      W: W, H: H, cell: cell, cellY: cellY, cellA: cell * cellY,
      h: new Float32Array(gw), map: new Uint16Array(gw * gh),
      plats: [], np: 0, nb: 0, pending: [], ops: [], stateAt: 0, trees: [],
      flakes: [], bands: [], active: 0, odd: 0, clumps: [], chars: [], held: null,
      px: -1, py: -1, lastPx: -1, lastPy: -1, pvx: 0, pvy: 0, pointerAt: 0,
      groundDirty: false, slide: null, slides: 0, live: [], groundAt: 0,
      mean: 0, sweep: 0, K: 1, keff: 1, checkAt: 0, logAt: 0, nextSpawn: 2,
      maxBalls: Math.round(clamp(W / 380, 4, 10) * ({ none: 0, crowd: 1.8 }[opt("rivals", "some")] ?? 1)),
      deep: 0.56 * clamp(opt("depth", 100) / 100, 0.1, 1), windy: { calm: 0.35, stormy: 2 }[opt("wind", "breezy")] ?? 1, manMass: Math.PI * 26 * 26, fullMass: 1.9 * Math.PI * 36 * 36,
      gems: [], gemAt: 0, flags: [], planted: 0, stomps: 0, cracks: 0, splats: 0,
      // players: 0 pointer, 1 WASD + Space, 2 arrows + Enter
      players: [
        { c: null, at: 1.5, joined: true, l: false, r: false, keyAt: -9 },
        { c: null, at: 0, joined: false, l: false, r: false, keyAt: -9 },
        { c: null, at: 0, joined: false, l: false, r: false, keyAt: -9 }
      ],
      gustAt: 30 + Math.random() * 40, gustEnd: 0, gustDir: 1,
      landed: 0, flakeTime: 0, fixed: false, hvx: 0, hvy: 0, open: 0, going: [], small: null, bare: null
    }

    // sections: each frosts over, packs with snow, then stays (a platform) or gives way
    var secs = info.sections || [], n = Math.min(secs.length, 30000), c, y
    S.nb = n
    S.bX0 = new Int16Array(n); S.bY0 = new Int16Array(n); S.bX1 = new Int16Array(n); S.bY1 = new Int16Array(n)
    S.bM = new Float32Array(n); S.bCap = new Float32Array(n); S.bDue = new Float32Array(n)
    S.bSt = new Uint8Array(n)      // 0 taking snow, 1 solid platform, 2 gone
    S.bLvl = new Uint8Array(n); S.bCreep = new Float32Array(n)
    S.bPlat = new Int16Array(n)
    for (i = 0; i < n; i++) {
      var q = secs[i]
      S.bX0[i] = q[0]; S.bY0[i] = q[1]; S.bX1[i] = q[2]; S.bY1[i] = q[3]
      S.bCap[i] = (q[2] - q[0] + 1) * (q[3] - q[1] + 1) * (0.8 + Math.random() * 0.5)
      S.bPlat[i] = -1
      for (y = q[1]; y <= q[3] && y < gh; y++)
        for (c = q[0]; c <= q[2] && c < gw; c++) if (!S.map[y * gw + c]) S.map[y * gw + c] = i + 1
    }

    // platforms: a section each, or where a slot had none, a strong edge that
    // snow builds a ledge on
    var plan = info.platforms || []
    for (i = 0; i < plan.length && i < 400; i++) {
      y = plan[i][0]
      var x0 = Math.max(0, plan[i][1]), x1 = Math.min(gw - 1, plan[i][2])
      var bi = plan[i].length > 3 && plan[i][3] < n ? plan[i][3] : -1
      if (y < 4 || y >= gh - 3 || x1 - x0 < 4) continue
      var xa = x0 * cell, xb = (x1 + 1) * cell
      S.plats.push({ y: y, x0: x0, x1: x1, xa: xa, xb: xb, top: (y - 1.8) * cellY, frac: 1 - y / gh,
        fill: 0, solid: false, buried: false, need: (xb - xa) * 10, box: bi,
        snow: ledgeComp.createObject(ledgeLayer, { x: xa - 4, y: (y + 0.5) * cellY - 18, width: xb - xa + 8, seed: i * 7.3 }),
        item: bi >= 0 ? null : slabComp.createObject(slabLayer, { x: xa + 2, y: y * cellY - 1, width: xb - xa - 4 }) })
      if (bi >= 0) S.bPlat[bi] = S.plats.length - 1
      else for (c = x0; c <= x1; c++) if (!S.map[y * gw + c]) S.map[y * gw + c] = n + S.plats.length
    }
    S.np = S.plats.length

    // flakes: bigger and more of them at higher speed, a good third in front
    var big = 1.6 * Math.pow(speed, 0.3)
    var count = Math.round(clamp(W * H / 7000 * Math.pow(speed, 0.3), 120, 900) * clamp(opt("flakes", 100) / 100, 0.3, 2))
    var areaSum = 0, vySum = 0
    // Flakes ride in bands: one item per band moves each frame and carries its
    // two dozen flakes along, which costs far less than moving every flake.
    for (i = 0; i < 40; i++) {
      var front = i % 8 < 3
      var bz = front ? 0.75 + Math.random() * 0.25 : 0.25 + Math.random() * 0.45
      S.bands.push({ x: 0, y: 0, z: bz, fg: front, vy: (32 + bz * 78) * Math.pow(speed, 0.3) * rush, vx: (Math.random() - 0.5) * 10,
        sw: 6 + Math.random() * 18, fr: 0.5 + Math.random() * 1.4, ph: Math.random() * 6.28,
        item: bandComp.createObject(front ? frontLayer : backLayer) })
    }
    for (i = 0; i < count; i++) {
      var B = S.bands[i % 40], fg = B.fg, z = B.z, vy = B.vy
      var size = (fg ? (2.6 + z * 3.4) * big : (1.4 + z * 2.8) * big) * (0.85 + Math.random() * 0.3)
      areaSum += size * size * 0.785
      vySum += vy
      // ox, oy: where it hangs in its band; aim: the row it may start to settle from
      S.flakes.push({ x: 0, y: 0, ox: 0, oy: 0, cy: -1, aim: 0, since: 0, fg: fg, b: B, on: false,
        area: size * size * 0.785, half: size / 2, tk: 0, stuck: 0, op: fg ? 0.9 : 0.5 + z * 0.45,
        item: flakeComp.createObject(B.item, { width: size, height: size, opacity: fg ? 0.9 : 0.5 + z * 0.45 }) })
    }
    // How much pile one flake makes, per px of its own area: one ratio for the
    // run, so the screen fills in about 20 minutes at speed 1. Starts as a guess,
    // fixed once the real landing rate has been seen.
    S.count = count
    S.areaMean = areaSum / count
    // less the quiet start, which hardly piles anything
    S.needed = 0.8 * S.deep * gw * gh / (1200 / speed - 0.6 * quiet)
    S.K = 0.3 * S.needed * S.cellA / (count / (H / (vySum / count)) * S.areaMean)

    // a few pines along the drifts
    var nt = Math.round(W / 430 * ({ none: 0, forest: 3 }[opt("trees", "some")] ?? 1)), tx = 0
    for (i = 0; i < nt; i++) {
      tx = (i + 0.2 + Math.random() * 0.6) * W / nt
      S.trees.push({ id: i + 1, x: tx, y: 0, top: 0, span: 1, hw: 0, load: 0, cap: 1, shookAt: 0, since: 0, planted: false, at: Math.random() * 25, item: treeComp.createObject(treeLayer, { size: 1.0 + Math.random() * 1.0 }) })
    }

    for (i = 0; i < 700; i++) S.clumps.push({ on: false, x: 0, y: 0, vx: 0, vy: 0, m: 0, delay: 0, row: -1, skip: 0,
      item: clumpComp.createObject(clumpLayer) })
    for (i = 0; i < 40; i++) S.gems.push({ on: false, x: 0, y: 0, vx: 0, vy: 0, sup: -2, skip: -9, rot: 0, free: 0, die: 0,
      item: gemComp.createObject(gemLayer, { cut: i }) })
    s = S
    ready = true
  }

  function groundY(x) {
    var S = s, f = x / S.cell - 0.5
    var a = Math.floor(f)
    var t = f - a
    var h0 = S.h[clamp(a, 0, gw - 1)], h1 = S.h[clamp(a + 1, 0, gw - 1)]
    return S.H - (h0 + (h1 - h0) * t) * S.cellY
  }

  // ---- snow mass -----------------------------------------------------
  // A hump of volume v centred on column cx, w columns to each side.
  // What lands rolls downhill to where the slope eases off: a flake (settle) to
  // the nearest hollow, so falling snow lies smooth; anything heavier only off a
  // real slope, so it builds a mound where it came down.
  function depositGround(cx, v, w, settle) {
    if (v < 0.002) return   // the pile is as deep as it gets: nothing to draw
    var S = s, h = S.h, give = settle ? 0.2 : 0.5
    {
      for (var n = 0; n < 10; n++) {
        var here = h[cx] - give, l = cx > 0 ? h[cx - 1] : 1e9, r = cx < gw - 1 ? h[cx + 1] : 1e9
        if (l < here && l <= r) cx--
        else if (r < here) cx++
        else break
      }
    }
    w = w || clamp(Math.round(Math.sqrt(v)) + 2, 3, 8)
    var norm = (w + 1) * (w + 1), top = gh * 0.93
    for (var d = -w; d <= w; d++) {
      var c = cx + d
      if (c < 0) c = 0
      else if (c >= gw) c = gw - 1
      var nv = h[c] + v * (w + 1 - (d < 0 ? -d : d)) / norm
      h[c] = nv > top ? top : nv
    }
    S.groundDirty = true
  }

  function clump(x, y, m, vx, vy, delay, skip) {
    var S = s, list = S.clumps
    for (var i = 0; i < list.length; i++) {
      var c = list[i]
      if (c.on) continue
      c.on = true; c.x = x; c.y = y; c.m = m; c.vx = vx; c.vy = vy; c.delay = delay; c.skip = skip || 0
      c.row = Math.floor(y / S.cellY)
      var size = clamp(Math.sqrt(m * S.cellA) * 0.5, 2.5, 7)
      c.item.width = size
      c.item.visible = delay <= 0
      c.item.x = x - size / 2
      c.item.y = y - size / 2
      return
    }
    depositGround(clamp(Math.floor(x / S.cell), 0, gw - 1), m)   // pool busy: it still arrives
  }

  // Snow lands on section j at grid point (x, y), leaving a hump about r cells
  // across, and dusts the rest of the section a little. False if the section is
  // not taking any more.
  function boxAdd(j, v, x, y, r) {
    var S = s
    if (S.bSt[j] !== 0) return false
    S.bM[j] += 3.5 * v
    var a = Math.min(1, 1.78 * v / (Math.PI * r * r))
    if (a > 0.004) S.ops.push(0, x, y, r, a)   // less would not show
    S.bCreep[j] += 0.35 * v / S.bCap[j]
    if (S.bCreep[j] >= 0.03) { S.ops.push(1, j, S.bCreep[j], 0, 0); S.bCreep[j] = 0 }
    var q = S.bM[j] / S.bCap[j], lvl = q >= 1 ? 40 : Math.floor(q * 40)
    if (lvl !== S.bLvl[j]) {
      S.bLvl[j] = lvl
      if (S.bPlat[j] >= 0) { S.plats[S.bPlat[j]].fill = Math.min(1, q) }
    }
    if (q >= 1) {
      if (S.bPlat[j] >= 0) { S.bSt[j] = 1; S.plats[S.bPlat[j]].solid = true; S.ops.push(2, j, 0, 0, 0) }
      // Packed and not a platform: it holds a while, then gives way.
      else if (S.bDue[j] === 0) { S.bDue[j] = clock + (2 + Math.random() * 9) / (rush * rush); S.pending.push(j) }
    }
    return true
  }

  // Does what is on the screen stand out at this cell (the ink of a letter, the
  // body of a window)? With no capture to look at, the whole section does.
  function inked(c, r) {
    var a = s.small, b = s.bare
    if (!a) return true
    var i = (r * gw + c) * 4
    var d = 0.3 * (a[i] - b[i]) + 0.6 * (a[i + 1] - b[i + 1]) + 0.1 * (a[i + 2] - b[i + 2])
    return d > 14 || d < -14
  }
  // The section whose top edge snow could rest on at this cell, or -1.
  function restsOn(c, r) {
    var S = s, id = S.map[r * gw + c]
    if (!id || id > S.nb || S.bSt[id - 1] !== 0 || !inked(c, r)) return -1
    var over = r > 0 ? S.map[(r - 1) * gw + c] : 0
    if (over && over <= S.nb && S.bSt[over - 1] !== 2 && inked(c, r - 1)) return -1
    return id - 1
  }

  // A packed section lets go: it comes down as clumps, and what it was is gone.
  function giveWay(j, vx) {
    var S = s
    if (S.bSt[j] !== 0) return
    var w = S.bX1[j] - S.bX0[j] + 1, hh = S.bY1[j] - S.bY0[j] + 1
    var m = Math.min(S.bM[j], S.bCap[j] * 1.5) * 0.3 + w * hh * 0.35, n = clamp(Math.round(w * hh / 2.5), 4, 36)
    S.bSt[j] = 2; S.bM[j] = 0; S.bDue[j] = 0
    S.going.push({ j: j, g: 0 })
    // loose snow from all through it, the underside first
    for (var k = 0; k < n; k++) {
      var ry = Math.random()
      clump((S.bX0[j] + Math.random() * w) * S.cell, (S.bY0[j] + ry * hh) * S.cellY, m / n,
        vx + (Math.random() - 0.5) * 30, Math.random() * 30, (1 - ry) * 0.7 + Math.random() * 0.2, j + 1)
    }
  }

  // The slope around column cx has let go. Work out where the snow comes to rest
  // (nothing steeper than `rest`), and let it move there over the next moment.
  function startSlide(cx) {
    var S = s, h = S.h, a = Math.max(0, cx - 70), b = Math.min(gw - 1, cx + 70), n = b - a + 1
    var g = new Float32Array(n), k, big = 0
    for (k = 0; k < n; k++) g[k] = h[a + k]
    for (var pass = 0; pass < 500; pass++) {
      var most = 0
      for (var q = 0; q < n - 1; q++) {
        k = pass & 1 ? n - 2 - q : q
        var d = g[k] - g[k + 1]
        if (d > rest) d = (d - rest) * 0.5
        else if (d < -rest) d = (d + rest) * 0.5
        else continue
        g[k] -= d; g[k + 1] += d
        if (d > most) most = d
        else if (-d > most) most = -d
      }
      if (most < 0.01) break
    }
    for (k = 0; k < n; k++) { g[k] -= h[a + k]; if (g[k] < -big) big = -g[k] }
    S.slide = { a: a, d: g, t: 0, dur: 0.45 + Math.min(0.8, big * 0.05) }
    S.slides++
    // a puff of powder off the face
    for (k = 0; k < n; k += 2)
      if (g[k] < -1.5 && Math.random() < 0.5)
        clump((a + k + 0.5) * S.cell, S.H - h[a + k] * S.cellY - 2, 0.05, (Math.random() - 0.5) * 120, -40 - Math.random() * 90, Math.random() * 0.3, 0)
  }

  // Take the ground snow inside a circle; what was above drops into the hole.
  function carve(x, y, rc, limit) {
    var S = s, h = S.h, cell = S.cell
    var c0 = Math.max(0, Math.floor((x - rc) / cell)), c1 = Math.min(gw - 1, Math.floor((x + rc) / cell))
    var vol = 0
    for (var c = c0; c <= c1; c++) {
      var dx = (c + 0.5) * cell - x
      if (dx >= rc || dx <= -rc) continue
      var half = Math.sqrt(rc * rc - dx * dx)
      var yb = Math.min(S.H, y + half), gy = S.H - h[c] * S.cellY
      if (gy >= yb) continue
      var rem = Math.min(limit, yb - Math.max(y - half, gy))
      if (rem <= 0) continue
      h[c] -= rem / S.cellY
      vol += rem / S.cellY
    }
    if (vol > 0) S.groundDirty = true
    return vol
  }

  function stepClumps(dt, wind) {
    var S = s, list = S.clumps, map = S.map, h = S.h, nb = S.nb
    for (var i = 0; i < list.length; i++) {
      var c = list[i]
      if (!c.on) continue
      if (c.delay > 0) {
        c.delay -= dt
        if (c.delay <= 0) c.item.visible = true
        continue
      }
      c.vy += 900 * dt
      c.vx += (wind * 0.4 - c.vx) * 0.6 * dt
      c.x += c.vx * dt
      c.y += c.vy * dt
      var col = Math.floor(c.x / S.cell)
      if (col < 0) col = 0
      else if (col >= gw) col = gw - 1
      var landed = false
      if (c.y >= S.H - h[col] * S.cellY) {
        depositGround(col, c.m)
        landed = true
      } else if (c.vy > 0) {
        var row = Math.floor(c.y / S.cellY)
        for (var r = Math.max(0, c.row + 1); r <= row && r < gh && !landed; r++) {
          var id = map[r * gw + col]
          if (!id || id === c.skip) continue
          if (r >= gh - h[col] - 1) continue
          if (id > nb) {
            var P = S.plats[id - nb - 1]
            if (!P.solid && P.frac <= S.open) { P.fill += c.m * S.cellA / P.need; landed = true }
          } else if (restsOn(col, r) >= 0 && Math.random() < 0.8 && boxAdd(id - 1, c.m, c.x / S.cell, r + 0.4, clamp(Math.sqrt(c.m) * 1.1, 1, 6))) landed = true
          else if (Math.random() < 0.1) c.skip = id
        }
        c.row = row
      }
      if (landed) { c.on = false; c.item.visible = false; continue }
      c.item.x = c.x - c.item.width / 2
      c.item.y = c.y - c.item.width / 2
    }
  }

  // ---- pines ---------------------------------------------------------
  // A pine's boughs catch the flakes that would have landed under it. The load
  // shows on the boughs, and comes off in one go around the tree: when it gets
  // too heavy, in a gust, or when somebody brushes past the trunk.
  function shed(T, push) {
    var sz = T.item.size, n = clamp(Math.round(T.load * 1.5), 6, 24)
    for (var k = 0; k < n; k++) {
      var u = 0.2 + Math.random() * 0.8, side = Math.random() < 0.5 ? -1 : 1
      clump(T.x + side * T.hw * u * (0.55 + Math.random() * 0.45), T.top + u * T.span, T.load / n,
        side * (15 + Math.random() * 45) + push, -Math.random() * 40, Math.random() * 0.25, 0)
    }
    T.load = 0
    T.shookAt = clock
    T.item.snow = 0
    T.item.shake()
  }

  function stepTrees(gust) {
    var S = s, trees = S.trees, chars = S.chars, live = []
    for (var i = 0; i < trees.length; i++) {
      var T = trees[i]
      if (!T.planted || clock - T.since < 5) continue
      var sz = T.item.size
      T.top = T.y - 108 * sz; T.span = 94 * sz; T.hw = 39 * sz; T.cap = 12 * sz * sz
      live.push(T)
      T.item.snow = Math.min(1, T.load / T.cap)
      if (clock - T.shookAt < 1.5) continue
      var go = T.load >= T.cap || (gust !== 0 && T.load > T.cap * 0.3 && Math.random() < 0.05), push = gust * 0.3
      for (var k = 0; k < chars.length && !go; k++) {
        var c = chars[k]
        if (T.load > T.cap * 0.2 && Math.abs(c.x - T.x) < 8 * sz + c.wide && c.y > T.y - 40 * sz && c.y < T.y + 20 && Math.abs(c.vx) > 20) {
          go = true; push = c.vx * 0.15
        }
      }
      if (go) shed(T, push)
    }
    S.live = live
  }

  // ---- characters ----------------------------------------------------
  function sizeUp(c) {
    if (c.kind === "ball") {
      c.r = Math.sqrt(c.m / Math.PI); c.tall = c.r * 2; c.wide = c.r
    } else {
      c.r = Math.sqrt(c.m / (1.9 * Math.PI)); c.tall = c.r * 3.62; c.wide = c.r * 1.1
      c.item.r1 = c.r; c.item.r2 = c.r * 0.76; c.item.r3 = c.r * 0.57
    }
  }
  // Small is quick and springy, big is slow; snowmen barely move.
  function heft(c) { return c.kind === "ball" ? clamp((c.r - 9) / 17, 0, 1) : clamp((c.r - 19) / 17, 0, 1) }
  // The tiers are up to about 200 px apart: a jump and an air hop (0.6 of a jump
  // more) must get even the heaviest up to the next one.
  function jumpH(c) { return (c.kind === "ball" ? 240 - 40 * heft(c) : 195 - 15 * heft(c)) * (c.full ? 1.15 : 1) }
  function runV(c) { return c.kind === "ball" ? 270 - 100 * heft(c) : 66 - 14 * heft(c) }
  function airV(c) { return c.kind === "ball" ? 440 - 90 * heft(c) : 340 }
  // How far down is no harm. Deep snow is a soft landing. Past 1.9 times this it splats.
  function fallMax(c, soft) { return (c.kind === "ball" ? 500 : 460) * (soft ? 1.6 : 1) }

  function canEat(a, b) {
    if (a === b || a.dead || b.dead || a.held || b.held) return false
    // a snowball eats crystals and nothing else
    return a.kind === "man" && !a.full && a.hurt < clock && b.hurt < clock && (b.kind === "ball" || a.m > b.m * 1.1)
  }

  function addChar(kind, m, x, y) {
    var c = { kind: kind, m: m, r: 1, tall: 2, wide: 1, x: x, y: y, vx: 0, vy: 0, sup: -2, apex: y, ignore: -9,
      think: 0.3 + Math.random() * 0.5, goalX: x, pSup: -3, pTx: 0, wx: x, wy: y, wt: 0, face: Math.random() < 0.5 ? -1 : 1,
      rot: 0, sq: 1, bob: 0, lift: 0, tilt: 0, full: 0, hop: 0, v2: 0, offAt: -9, hurt: 0, stun: 0, held: false, packing: false, dead: false, lunge: false, pl: -1,
      item: (kind === "ball" ? ballComp : manComp).createObject(actorLayer) }
    sizeUp(c)
    s.chars.push(c)
    return c
  }

  function toMan(c) {
    c.item.destroy()
    c.kind = "man"
    c.item = manComp.createObject(actorLayer, { hero: c.pl >= 0, cap: capTones[Math.max(0, c.pl)] })
    c.rot = 0; c.pSup = -3; c.goalX = c.x; c.think = 1.5
    sizeUp(c)
  }

  function kill(c) {
    if (c.dead) return
    c.dead = true
    if (s.held === c) s.held = null
    if (c.pl >= 0 && s.players[c.pl].c === c) { s.players[c.pl].c = null; s.players[c.pl].at = clock + 3 }
    c.item.destroy()
  }

  // Back into the snow it was made of.
  function splat(c) {
    var S = s, vol = c.m / S.cellA, bits = c.kind === "ball" ? 14 : 26
    var onGround = c.y >= groundY(c.x) - 6
    if (onGround) { depositGround(clamp(Math.floor(c.x / S.cell), 0, gw - 1), vol * 0.5); vol *= 0.5 }
    for (var k = 0; k < bits; k++)
      clump(c.x + (Math.random() - 0.5) * c.wide * 2, c.y - Math.random() * c.tall, vol / bits,
        (Math.random() - 0.5) * 320 + c.vx * 0.2, -90 - Math.random() * 260, 0, 0)
    kill(c)
  }

  function eat(a, b) {
    a.m += b.m * 0.8
    a.sq = 1.28
    for (var k = 0; k < 3; k++)
      clump(b.x + (Math.random() - 0.5) * b.wide, b.y - b.tall * 0.5, 0.2, (Math.random() - 0.5) * 200, -120 - Math.random() * 120, 0, 0)
    kill(b)
    grown(a)
  }

  // After it has put on weight: the next size, or full.
  function grown(c) {
    c.m = Math.min(c.m, s.fullMass)
    if (c.kind === "ball" && c.m >= s.manMass) toMan(c)
    else sizeUp(c)
    if (c.kind === "man" && c.m >= s.fullMass && !c.full) { c.full = clock + (c.pl >= 0 ? 12 : 6); c.item.full = true; c.think = 0 }
  }

  // ---- crystals ------------------------------------------------------
  function gem(x, y, vx, vy, free) {
    var S = s
    for (var i = 0; i < S.gems.length; i++) {
      var g = S.gems[i]
      if (g.on) continue
      g.on = true; g.x = x; g.y = y; g.vx = vx; g.vy = vy; g.sup = -2; g.skip = -9
      g.free = clock + (free || 0); g.die = 0; g.rot = Math.random() * 60; g.ph = Math.random() * 6.28
      g.item.x = x; g.item.y = y; g.item.opacity = 1; g.item.visible = true
      return
    }
  }
  // Some of c comes off as crystals, for anybody to pick up.
  function lose(c, share, n) {
    var floor = c.kind === "ball" ? 200 : s.manMass
    c.m = Math.max(floor, c.m * (1 - share))
    c.full = 0
    if (c.kind === "man") c.item.full = false
    sizeUp(c)
    for (var k = 0; k < n; k++) gem(c.x, c.y - c.tall * 0.6, (Math.random() - 0.5) * 420, -220 - Math.random() * 160, 0.5)
    for (k = 0; k < 6; k++) clump(c.x + (Math.random() - 0.5) * c.wide * 2, c.y - Math.random() * c.tall * 0.6, 0.3, (Math.random() - 0.5) * 300, -80 - Math.random() * 180, 0, 0)
  }
  function stepGems(dt, wind) {
    var S = s, W = S.W, plats = S.plats, chars = S.chars, i, k, n = 0
    for (i = 0; i < S.gems.length; i++) if (S.gems[i].on) n++
    if (clock >= S.gemAt && n < 26) {
      S.gemAt = clock + 3000 / W * (0.6 + Math.random() * 0.8)
      gem(30 + Math.random() * (W - 60), -24, (Math.random() - 0.5) * 30, 100, 0)
    }
    for (i = 0; i < S.gems.length; i++) {
      var g = S.gems[i]
      if (!g.on) continue
      g.ph += dt * 1.7
      if (g.sup === -2) {
        g.vy += (105 - g.vy) * Math.min(1, dt * 2.2); g.vx += (wind * 0.5 - g.vx) * Math.min(1, dt * 1.5)
        g.x += (g.vx + Math.sin(g.ph) * 22) * dt
        g.x = clamp(g.x, 14, W - 14)
        var ny = g.y + g.vy * dt, gy = groundY(g.x) - 13
        g.rot += dt * 40
        if (g.vy > 0) for (k = 0; k < plats.length; k++) {
          var P = plats[k]
          if (!P.solid || P.buried || k === g.skip || g.x < P.xa + 4 || g.x > P.xb - 4 || g.y > P.top - 13 || ny < P.top - 13) continue
          if (Math.random() < 0.3) g.skip = k
          else { g.sup = k; g.die = clock + 24; ny = P.top - 13; break }
        }
        if (g.sup === -2 && ny >= gy) { g.sup = -1; g.die = clock + 24; ny = gy }
        g.y = ny
      } else {
        if (g.sup >= 0 && plats[g.sup].buried) g.sup = -1
        g.y = (g.sup >= 0 ? plats[g.sup].top : groundY(g.x)) - 13
        var left = g.die - clock
        if (left <= 0) { g.on = false; g.item.visible = false; continue }
        g.item.opacity = Math.min(1, left / 3)
      }
      g.item.x = g.x; g.item.y = g.y + (g.sup === -2 ? 0 : Math.sin(g.ph * 1.4) * 2)
      g.item.rotation = g.rot
      g.item.glint = Math.max(0, Math.sin(g.ph * 1.3))
      if (clock < g.free) continue
      for (k = 0; k < chars.length; k++) {
        var c = chars[k], my = clamp(g.y, c.y - c.tall, c.y), dx = g.x - c.x, dy = g.y - my
        if (c.dead || c.full || c.held || dx * dx + dy * dy > (c.wide + 13) * (c.wide + 13)) continue
        c.m += c.kind === "ball" ? 230 : 430
        c.sq = 1.2
        grown(c)
        for (var q = 0; q < 4; q++) clump(g.x, g.y, 0.04, (Math.random() - 0.5) * 240, -60 - Math.random() * 160, 0, 0)
        g.on = false; g.item.visible = false
        break
      }
    }
  }

  // ---- flags ---------------------------------------------------------
  // Full grown and out of time: its flag stays, the rest of it is crystals again.
  function plant(c) {
    var S = s, who = c.pl, mine = 0, i, F
    for (i = S.flags.length - 1; i >= 0; i--) {
      F = S.flags[i]
      // somebody else's right there comes down
      if (F.sup === c.sup && Math.abs(F.x - c.x) < 70) { F.item.destroy(); S.flags.splice(i, 1) }
      else if (F.pl === who && ++mine >= (who < 0 ? 4 : 5)) { F.item.destroy(); S.flags.splice(i, 1) }
    }
    S.flags.push({ x: c.x, y: c.y, sup: c.sup, pl: who, item: flagComp.createObject(flagLayer, { x: c.x, y: c.y, tone: who >= 0 ? capTones[who] : "#8593a8" }) })
    S.planted++
    for (i = 0; i < 9; i++) gem(c.x, c.y - c.tall * 0.6, (Math.random() - 0.5) * 900, -300 - Math.random() * 260, 0.6)
    splat(c)
  }
  function stepFlags() {
    var S = s, best = null, i, F
    for (i = 0; i < S.flags.length; i++) {
      F = S.flags[i]
      if (F.sup >= 0 && S.plats[F.sup].buried) F.sup = -1
      F.y = F.sup >= 0 ? S.plats[F.sup].top : groundY(F.x) + 2
      if (!best || F.y < best.y) best = F
    }
    for (i = 0; i < S.flags.length; i++) {
      F = S.flags[i]
      F.item.y = F.y; F.item.room = clamp((F.y - 4) / 74, 0.4, 1); F.item.wave = clock * 5 + F.x; F.item.best = F === best
    }
  }

  function launch(c, vx, vy) {
    c.sup = -2; c.vx = vx; c.vy = vy; c.apex = c.y; c.pSup = -3; c.hop = 1; c.v2 = 0
  }
  // The one hop in the air. A fall counts from here again.
  function airHop(c, v) {
    c.vy = -v; c.hop = 0; c.v2 = 0; c.apex = c.y; c.sq = 1.25
    for (var k = -1; k <= 1; k++) clump(c.x + k * c.wide * 0.6, c.y, 0.05, k * 120, 60, 0, 0)
  }
  function hopV(c) { return Math.sqrt(2 * grav * 0.6 * jumpH(c)) }

  // Can c jump from (sx, sy) and come down on (tx, ty)? Leaves the take-off
  // velocity in s.hvx, s.hvy, and in s.hv2 that of the air hop at the top, if it takes one.
  function hopCalc(c, sx, sy, tx, ty) {
    var S = s, dy = sy - ty, H = Math.max(dy, 0) + 30, J = jumpH(c)
    if (H - dy > fallMax(c) * 0.85) return false
    S.hv2 = 0
    if (H <= J) {
      var vy0 = Math.sqrt(2 * grav * H), t = vy0 / grav + Math.sqrt(2 * (H - dy) / grav), vx = (tx - sx) / t
      if (Math.abs(vx) <= airV(c)) { S.hvx = vx; S.hvy = -vy0; return true }
    }
    H = Math.max(H, J + 40)
    if (H > J * 1.58) return false
    var v1 = Math.sqrt(2 * grav * J), v2 = Math.sqrt(2 * grav * (H - J))
    vx = (tx - sx) / ((v1 + v2) / grav + Math.sqrt(2 * (H - dy) / grav))
    if (Math.abs(vx) > airV(c)) return false
    S.hvx = vx; S.hvy = -v1; S.hv2 = v2
    return true
  }

  // Where to next: run from whatever can eat it, go after what it can eat,
  // otherwise wander. Looks at staying on this level and at every platform (and
  // the ground) it could jump to from here, and takes the best.
  function decide(c) {
    var S = s, chars = S.chars, plats = S.plats, W = S.W
    var threat = null, prey = null, td = 400 * 400, pd = 900 * 900, i
    for (i = 0; i < chars.length; i++) {
      var o = chars[i]
      if (o === c || o.dead || o.held) continue
      var dx = o.x - c.x, dy = (o.y - c.y) * 1.4, d2 = dx * dx + dy * dy
      if (canEat(o, c)) { if (d2 < td) { td = d2; threat = o } }
      else if (canEat(c, o) && d2 < pd) { pd = d2; prey = o }
    }
    if (!threat && !c.full) for (i = 0; i < S.gems.length; i++) {
      // crystals: the ones lying about, or nearly down
      var G = S.gems[i]
      if (!G.on || (G.sup === -2 && groundY(G.x) - G.y > 260)) continue
      dx = G.x - c.x; dy = (G.y - c.y) * 1.6; d2 = dx * dx + dy * dy
      if (d2 < pd) { pd = d2; prey = G }
    }
    var flee = threat !== null && !c.full, gx, gy
    c.lunge = false
    if (c.full) { gx = c.x; gy = -3000; c.lunge = true }   // up, as high as there is time for
    else if (flee) { gx = threat.x; gy = threat.y }
    else if (prey) { gx = prey.x; gy = prey.y; c.lunge = pd < 260 * 260 }
    else {
      if (clock > c.wt || (Math.abs(c.x - c.wx) < 30 && Math.abs(c.y - c.wy) < 40)) {
        c.wt = clock + 5 + Math.random() * 9
        var P0 = plats.length ? plats[Math.floor(Math.random() * plats.length)] : null
        if (P0 && P0.solid && !P0.buried && Math.random() < 0.7) { c.wx = (P0.xa + P0.xb) / 2; c.wy = P0.top }
        else { c.wx = 40 + Math.random() * (W - 80); c.wy = groundY(c.wx) }
        // Snowmen mostly stand about.
        if (c.kind === "man" && Math.random() < 0.55) { c.wx = c.x; c.wy = c.y }
      }
      gx = c.wx; gy = c.wy
    }
    function score(x, y) {
      var d = Math.sqrt((x - gx) * (x - gx) + (y - gy) * (y - gy) * 1.7)
      return flee ? d : -d
    }
    var onP = c.sup >= 0 ? plats[c.sup] : null
    var lo = onP ? onP.xa + 4 : c.wide + 6, hi = onP ? onP.xb - 4 : W - c.wide - 6
    var sx = clamp(flee ? c.x + (c.x >= gx ? 280 : -280) : gx, lo, hi)
    var best = score(sx, onP ? onP.top : groundY(sx)) + (flee ? 0 : 30), bGoal = sx, bSup = -3, bTx = 0
    var aV = airV(c), J = jumpH(c)
    for (i = 0; i < plats.length; i++) {
      var P = plats[i]
      if (i === c.sup || !P.solid || P.buried) continue
      var up = c.y - P.top
      if (up > J * 1.58 - 30 || -up > fallMax(c) * 0.8) continue
      var tx = clamp(c.x, P.xa + 8, P.xb - 8)
      var H = Math.max(up, 0) + 30
      if (H > J) H = Math.max(H, J + 40)
      var reach = aV * 0.88 * (H > J ? Math.sqrt(2 * J / grav) + Math.sqrt(2 * (H - J) / grav) + Math.sqrt(2 * (H - up) / grav)
        : Math.sqrt(2 * H / grav) + Math.sqrt(2 * (H - up) / grav))
      var from = clamp(clamp(c.x, tx - reach, tx + reach), lo, hi)
      if (Math.abs(tx - from) > reach) continue
      var sc = score(tx, P.top) - Math.abs(from - c.x) * 0.25 + Math.random() * 50
      if (sc > best) { best = sc; bGoal = from; bSup = i; bTx = tx }
    }
    if (onP) {
      // down to the ground from here
      for (var side = -1; side <= 1; side += 2) {
        var gxx = clamp(c.x + side * (60 + Math.random() * 200), 20, W - 20), gyy = groundY(gxx)
        if (!hopCalc(c, c.x, c.y, gxx, gyy)) continue
        sc = score(gxx, gyy) + Math.random() * 50
        if (sc > best) { best = sc; bGoal = c.x; bSup = -1; bTx = gxx }
      }
    }
    c.goalX = bGoal; c.pSup = bSup; c.pTx = bTx
    if (c.kind === "ball") {
      c.think = 0.35 + Math.random() * 0.6
      // A hop on the spot now and then, just because.
      if (!flee && !prey && !c.full && bSup === -3 && Math.random() < 0.12) launch(c, (Math.random() - 0.5) * 160, -Math.sqrt(2 * grav * J * (0.3 + Math.random() * 0.4)))
    } else c.think = c.full ? 0.3 : flee || prey ? 0.6 + Math.random() * 0.6 : 1.5 + Math.random() * 3
  }

  function stepChars(dt) {
    var S = s, chars = S.chars, plats = S.plats, W = S.W
    var near = Date.now() - S.pointerAt < 6000, steer = Date.now() - S.pointerAt < 4000
    for (var i = 0; i < chars.length; i++) {
      var c = chars[i]
      if (c.dead) continue
      var ball = c.kind === "ball", lift = 0
      var PL0 = c.pl >= 0 ? S.players[c.pl] : null
      var PL = c.pl > 0 ? S.players[c.pl] : null, kd = PL ? (PL.r ? 1 : 0) - (PL.l ? 1 : 0) : 0
      if (c.held) {
        c.x += (S.px - c.x) * Math.min(1, dt * 22)
        c.y += (S.py + c.tall / 2 - c.y) * Math.min(1, dt * 22)
        if (c.packing && c.r < 24) {
          var got = carve(c.x, c.y - c.r, Math.max(c.r, 9) + 4, 7)
          if (got > 0) { c.m += got * S.cellA * 0.3; sizeUp(c) }
        }
      } else if (c.sup === -2) {
        // in the air: one-way platforms, land on the first top crossed coming down
        if (c.v2 > 0 && c.vy >= -20) airHop(c, c.v2)
        c.vy += grav * dt
        if (c.pl === 0 && steer) c.vx += clamp((S.px - c.x) * 2 - c.vx, -600, 600) * Math.min(1, dt * 4)
        else if (kd) c.vx += clamp(kd * airV(c) - c.vx, -600, 600) * Math.min(1, dt * 7)
        c.x += c.vx * dt
        if (c.x < c.wide) { c.x = c.wide; c.vx = Math.abs(c.vx) * 0.5 }
        else if (c.x > W - c.wide) { c.x = W - c.wide; c.vx = -Math.abs(c.vx) * 0.5 }
        var ny = c.y + c.vy * dt
        if (c.y < c.apex) c.apex = c.y
        if (ball) c.rot += c.vx * dt / c.r * 57.3
        var landY = -1, sup = -1
        if (c.vy > 0) {
          var gy = groundY(c.x)
          if (ny >= gy) landY = gy
          for (var k = 0; k < plats.length; k++) {
            var P = plats[k]
            if (!P.solid || P.buried || k === c.ignore || c.x < P.xa || c.x > P.xb) continue
            if (P.top >= c.y - 0.5 && P.top <= ny && (landY < 0 || P.top < landY)) { landY = P.top; sup = k }
          }
        }
        if (landY >= 0) {
          c.y = landY
          var fell = landY - c.apex, safe = fallMax(c, sup === -1 && S.H - landY > 40)
          if (fell > safe * 1.9) { S.splats++; splat(c); continue }
          if (fell > safe) { S.cracks++; lose(c, 0.25, 2); c.stun = clock + 0.6 }
          c.sup = sup; c.v2 = 0; c.vx *= kd ? 0.8 : 0.4; c.vy = 0; c.sq = 0.72; c.ignore = -9; c.goalX = c.x
          c.think = Math.min(c.think, 0.15 + Math.random() * 0.2)
        } else c.y = ny
      } else {
        var onP = c.sup >= 0 ? plats[c.sup] : null
        if (onP && (onP.buried || groundY(c.x) < onP.top)) { c.sup = -1; onP = null }
        var sy = onP ? onP.top : groundY(c.x)
        c.think -= dt
        if (PL0 && PL0.want > clock && clock >= c.stun) { PL0.want = 0; jump(c, kd ? kd * airV(c) * 0.6 : c.vx); continue }
        if (clock < c.stun) { c.goalX = c.x; c.pSup = -3; c.think = 0.2 }
        else if (c.pl === 0 && steer) {
          // the pointer's: it goes where the pointer is
          c.goalX = clamp(S.px, c.wide, W - c.wide); c.pSup = -3; c.lunge = true; c.think = 0.4
        } else if (kd) {
          // a keyboard player's: it runs while the key is down
          c.goalX = clamp(c.x + kd * 200, c.wide, W - c.wide); c.pSup = -3; c.lunge = true; c.think = 0.4
        } else if (PL && clock - PL.keyAt < 4) {
          // and stands where it was left for a few seconds after
          c.goalX = c.x; c.pSup = -3; c.lunge = false; c.think = 0.4
        } else if (c.think <= 0) { decide(c); if (c.sup === -2) continue }
        var dx = c.goalX - c.x, v = runV(c)
        if (ball) {
          var want = dx > 4 ? v : (dx < -4 ? -v : 0)
          c.vx += (want - c.vx) * Math.min(1, dt * 7)
          c.x += c.vx * dt
          c.rot += c.vx * dt / c.r * 57.3
          if (want !== 0) c.face = want > 0 ? 1 : -1
        } else if (dx > 4 || dx < -4) {
          // snowmen shuffle along in little hops
          c.face = dx > 0 ? 1 : -1
          c.vx = c.face * v * (c.lunge ? 2.6 : 1)
          c.x += c.vx * dt
          c.bob += dt * (c.lunge ? 15 : 9)
          lift = Math.abs(Math.sin(c.bob)) * (4 + c.r * 0.14)
        } else c.vx = 0
        c.x = clamp(c.x, c.wide, W - c.wide)
        if (onP && (c.x < onP.xa - 2 || c.x > onP.xb + 2)) { launch(c, c.vx, 0); c.offAt = clock; continue }
        if (c.pSup > -3 && Math.abs(c.goalX - c.x) < 6) {
          var T = c.pSup >= 0 ? plats[c.pSup] : null
          var ty = T ? T.top : groundY(c.pTx), from = c.sup
          if ((!T || (T.solid && !T.buried)) && hopCalc(c, c.x, sy, c.pTx, ty)) {
            launch(c, S.hvx, S.hvy)
            c.v2 = S.hv2
            c.ignore = from
            c.sq = 1.25
            c.face = S.hvx >= 0 ? 1 : -1
          } else c.pSup = -3
        }
        if (c.sup !== -2) c.y = sy
        if (ball && c.m >= S.manMass) toMan(c)
      }
      if (c.full) {
        // it shakes harder as its time runs out, and plants with its feet on something
        c.tilt = Math.sin(clock * 40) * 8 * clamp(1 - (c.full - clock) / 4, 0, 1)
        if (clock > c.full && c.sup !== -2) { plant(c); continue }
      } else c.tilt = 0
      c.sq += (1 - c.sq) * Math.min(1, dt * 9)
      var it = c.item
      if (c.kind === "ball") {
        it.r = c.r
        it.x = c.x - c.r
        it.y = c.y - c.r * 2
        it.rot = c.rot
        it.squash = c.sq
        it.look += (c.face - it.look) * Math.min(1, dt * 8)
        it.visible = c.r > 3.5
      } else {
        it.x = c.x
        it.y = c.y + c.r * 0.1 - lift
        it.squash = c.sq
        it.tilt = c.tilt
        var close = near && Math.abs(S.px - c.x) < 220 && Math.abs(S.py - c.y) < 300
        it.look += ((close ? clamp((S.px - c.x) / 160, -1, 1) : c.face * 0.8) - it.look) * Math.min(1, dt * 6)
        it.wave = close || c.sup === -2
      }
    }

    // who touches whom
    var n = chars.length
    for (i = 0; i < n; i++) {
      var a = chars[i]
      if (a.dead || a.held) continue
      for (var j = i + 1; j < n; j++) {
        var b = chars[j]
        if (b.dead || b.held) continue
        var ddx = b.x - a.x
        if (Math.abs(ddx) > (a.wide + b.wide) * 0.9) continue
        if (Math.abs((a.y - a.tall / 2) - (b.y - b.tall / 2)) > (a.tall + b.tall) * 0.42) continue
        // down on somebody's head: that knocks crystals out of them, and bounces
        var up2 = a.sup === -2 && a.vy > 160 && a.y < b.y - b.tall * 0.35 ? a : (b.sup === -2 && b.vy > 160 && b.y < a.y - a.tall * 0.35 ? b : null)
        var low = up2 === a ? b : a
        if (up2 && low.hurt < clock) {
          S.stomps++
          low.hurt = clock + 1; up2.hurt = clock + 0.4
          low.sq = 0.6
          lose(low, 0.2, 2)
          launch(up2, up2.vx, -560)
          if (up2.pl < 0) up2.think = 0.2
        } else if (up2 || a.hurt > clock || b.hurt > clock) { /* clear of each other first */ }
        else if (canEat(a, b)) eat(a, b)
        else if (canEat(b, a)) eat(b, a)
        else {
          // an even match: bump apart
          var away = ddx >= 0 ? 1 : -1
          if (a.sup !== -2) { a.vx = -away * 120; a.goalX = clamp(a.x - away * 60, 10, W - 10); a.pSup = -3 }
          if (b.sup !== -2) { b.vx = away * 120; b.goalX = clamp(b.x + away * 60, 10, W - 10); b.pSup = -3 }
        }
        if (a.dead) break
      }
    }
    for (i = n - 1; i >= 0; i--) if (chars[i].dead) chars.splice(i, 1)
  }

  // A snowball works its way out of the pile.
  // n: the player it belongs to, if any.
  function spawn(n) {
    var hero = n >= 0
    var S = s
    if (hero) {
      // a player starts again from the flag planted last
      for (var q = S.flags.length - 1; q >= 0; q--) if (S.flags[q].pl === n) {
        var F = S.flags[q], b2 = addChar("ball", Math.PI * 144, F.x, F.y)
        b2.pl = n; b2.item.hero = true; b2.item.cap = capTones[n]; S.players[n].c = b2
        b2.hurt = clock + 1.5
        launch(b2, (Math.random() - 0.5) * 60, -300)
        return true
      }
    }
    for (var tries = 0; tries < 10; tries++) {
      var col = 6 + Math.floor(Math.random() * (gw - 12)), x = (col + 0.5) * S.cell
      if (S.h[col] < 2.2 && !hero) continue
      var crowded = false
      for (var i = 0; i < S.chars.length; i++) if (S.chars[i].kind === "man" && Math.abs(S.chars[i].x - x) < 260) crowded = true
      if (crowded) continue
      var r = 9 + Math.random() * 4, gy = groundY(x)
      if (S.h[col] >= 2.2) carve(x, gy + r * 0.5, r + 3, r * 1.4)
      if (hero) r = 12
      var c = addChar("ball", Math.PI * r * r, x, groundY(x))
      if (hero) { c.pl = n; c.item.hero = true; c.item.cap = capTones[n]; S.players[n].c = c }
      launch(c, (Math.random() - 0.5) * 180, -240 - Math.random() * 160)
      for (var k = 0; k < 4; k++) clump(x + (Math.random() - 0.5) * r * 2, gy - 2, 0.3, (Math.random() - 0.5) * 220, -150 - Math.random() * 150, 0, 0)
      return true
    }
    return false
  }

  // ---- pointer -------------------------------------------------------
  function pointerMove(x, y) { var S = s; if (!S) return; S.px = x; S.py = y; S.pointerAt = Date.now() }
  function pointerGone() { if (s) s.pointerAt = 0 }

  function jump(c, vx) {
    launch(c, vx, -Math.sqrt(2 * grav * jumpH(c)))
    c.sq = 1.25
    if (vx) c.face = vx > 0 ? 1 : -1
  }

  // WASD + Space: player 2. Arrows + Enter: player 3. First key brings them in.
  // Left / right run, Space / Enter (or up) jump, down drops through a platform.
  function key(code, down) {
    var S = s
    if (!S) return
    var n = 0, what = ""
    if (code === Qt.Key_A) { n = 1; what = "l" } else if (code === Qt.Key_D) { n = 1; what = "r" }
    else if (code === Qt.Key_W || code === Qt.Key_Space) { n = 1; what = "j" }
    else if (code === Qt.Key_S) { n = 1; what = "d" }
    else if (code === Qt.Key_Left) { n = 2; what = "l" } else if (code === Qt.Key_Right) { n = 2; what = "r" }
    else if (code === Qt.Key_Up || code === Qt.Key_Return || code === Qt.Key_Enter) { n = 2; what = "j" }
    else if (code === Qt.Key_Down) { n = 2; what = "d" }
    if (!n) return
    var P = S.players[n]
    if (what === "l") P.l = down
    else if (what === "r") P.r = down
    // let go early for a low jump
    if (!down && what === "j" && P.c && !P.c.dead && P.c.sup === -2 && P.c.hop && P.c.vy < -260) P.c.vy *= 0.55
    if (!down) return
    P.keyAt = clock
    if (!P.joined) { P.joined = true; P.at = clock }
    var c = P.c
    if (!c || c.dead || clock < c.stun) return
    var dir = (P.r ? 1 : 0) - (P.l ? 1 : 0)
    if (c.sup === -2) { if (what === "j") inAir(P, c, dir ? dir * airV(c) * 0.7 : c.vx); return }
    if (what === "j") jump(c, dir ? dir * airV(c) * 0.6 : c.vx)
    else if (what === "d" && c.sup >= 0) {
      var from = c.sup
      launch(c, c.vx, 0)
      c.ignore = from
    }
  }

  // Jump pressed off the ground: just over an edge it still counts as a jump, then
  // comes the air hop, and after that it is kept for the landing.
  function inAir(P, c, vx) {
    if (clock - c.offAt < 0.12) { c.offAt = -9; jump(c, vx) }
    else if (c.hop) { airHop(c, hopV(c)); c.vx = vx }
    else P.want = clock + 0.15
  }

  // A click: the pointer's snowball (or snowman) jumps, toward the pointer, as high
  // as the pointer is. A click well below it drops it through the platform.
  function press(x, y) {
    var S = s
    if (!S) return
    S.px = x; S.py = y; S.pointerAt = Date.now()
    var c = S.players[0].c
    if (!c || c.dead || clock < c.stun) return
    var vx = clamp((x - c.x) * 1.6, -airV(c), airV(c))
    if (c.sup === -2) { inAir(S.players[0], c, vx); return }
    if (c.sup >= 0 && y > c.y + 60) { var from = c.sup; launch(c, vx * 0.3, 0); c.ignore = from; return }
    jump(c, vx)
    c.vy = -Math.sqrt(2 * grav * clamp(c.y - y + 40, 70, jumpH(c)))
  }

  function release(x, y) {}

  // A flake starts again from the top. Most of the far ones and a few of the near
  // settle on whatever has a top to it below a row of their own choosing, so the
  // whole height of the screen gets some; the rest go by to the pile.
  function refall(f) {
    f.x = Math.random() * (s.W + 40) - 20; f.y = -8 - Math.random() * 60
    f.ox = f.x - f.b.x; f.oy = f.y - f.b.y
    f.cy = -1; f.tk = 0; f.since = clock
    f.aim = Math.random() < (f.fg ? 0.3 : 0.85) ? Math.random() * gh * 0.9 : gh
    f.item.x = f.ox - f.half; f.item.y = f.oy - f.half
  }

  // ---- frame ---------------------------------------------------------
  function step(dt) {
    var S = s
    if (!S) return
    var W = S.W, H = S.H, cell = S.cell, cellY = S.cellY, h = S.h, e = app.elapsed, speed = app.speed
    var i, k, x
    clock += dt
    var now = Date.now()

    if (S.lastPx >= 0 && dt > 0) {
      S.pvx += ((S.px - S.lastPx) / dt - S.pvx) * 0.3
      S.pvy += ((S.py - S.lastPy) / dt - S.pvy) * 0.3
    }
    S.lastPx = S.px; S.lastPy = S.py

    // A flake or two at first, a few dozen by the time a third of it has gone,
    // and only then the storm.
    var ramp = clamp(e / quiet, 0, 1)
    dim = 0.3 * ramp * ramp * (3 - 2 * ramp)
    var target = Math.round(2 + (S.flakes.length - 2) * ramp * ramp * ramp)

    // wind, with a gust now and then that shakes blobs loose
    var wind = (Math.sin(clock * 0.07) * 14 + Math.sin(clock * 0.23 + 1) * 7) * S.windy
    if (clock > S.gustAt) {
      S.gustEnd = clock + 2.6 + Math.random() * 1.6
      S.gustAt = S.gustEnd + (35 + Math.random() * 55) / S.windy
      S.gustDir = Math.random() < 0.5 ? -1 : 1
    }
    var gust = 0
    if (clock < S.gustEnd) {
      var gu = 1 - Math.abs((S.gustEnd - clock) / 2.1 - 1)
      gust = S.gustDir * 240 * Math.min(1.4, S.windy) * clamp(gu * 1.6, 0, 1)
      wind += gust
      if (S.nb && S.open > 0 && Math.random() < dt * 12) {
        var gj = Math.floor(Math.random() * S.nb)
        if (S.bPlat[gj] < 0 && 1 - S.bY1[gj] / gh <= S.open && S.bM[gj] > S.bCap[gj] * 0.6) giveWay(gj, gust * 0.5)
      }
    }

    if (!S.fixed && S.landed > 400 && clock > 12) {
      S.fixed = true
      S.K = 0.85 * S.needed * S.cellA / (S.landed / S.flakeTime * S.count * S.areaMean)
      console.log("snow: " + S.count + " flakes, " + S.np + " platforms, " + S.nb + " sections, each flake piles " + S.K.toFixed(2) + "x its own area")
    }
    S.keff = S.K * Math.max(0, 1 - S.mean / (S.deep * gh)) * app.warp / S.cellA
    var fillGain = 1.2 * Math.sqrt(speed) * app.warp

    stepTrees(gust)
    var live = S.live, nl = live.length
    var flakes = S.flakes, map = S.map, plats = S.plats, np = S.np, nb = S.nb
    for (i = 0; i < S.bands.length; i++) {
      var bd = S.bands[i]
      bd.ph += dt * bd.fr
      bd.x += (bd.vx + wind * bd.z + Math.sin(bd.ph) * bd.sw) * dt
      bd.y += bd.vy * dt
      // Left to fall all night a band would be millions of px down, where the
      // graphics card's numbers get coarse and flakes jitter: bring it back.
      if (bd.y > 20000 || bd.x > 20000 || bd.x < -20000) {
        for (k = 0; k < S.flakes.length; k++) {
          var fb = S.flakes[k]
          if (fb.b !== bd) continue
          fb.ox += bd.x; fb.oy += bd.y
          fb.item.x = fb.ox - fb.half; fb.item.y = fb.oy - fb.half
        }
        bd.x = 0; bd.y = 0
      }
      bd.item.x = bd.x
      bd.item.y = bd.y
    }
    // Falling flakes are looked at every other frame, half of them each time: in
    // two frames none gets further than about a cell.
    var odd = S.odd = 1 - S.odd, fresh = (target - S.active) * dt * 3
    for (i = 0; i < flakes.length; i++) {
      var f = flakes[i]
      if (!f.on) {
        // the first ones are the small, far ones
        if (fresh > 0 && !(f.fg && ramp < 0.35) && Math.random() * (flakes.length - S.active) < fresh) {
          f.on = true; S.active++; f.item.visible = true
          refall(f)
        }
        continue
      }
      var bn = f.b
      if (f.stuck > 0) {
        // come to rest: it lies there a moment, and melts into the snow it leaves
        f.stuck -= dt
        f.item.x = f.x - f.half - bn.x
        f.item.y = f.y - f.half - bn.y
        f.item.opacity = f.op * clamp(f.stuck / 0.7, 0, 1)
        if (f.stuck <= 0) {
          f.item.opacity = f.op
          if (S.active > target) { f.on = false; S.active--; f.item.visible = false }
          else refall(f)
        }
        continue
      }
      if ((i & 1) === odd) continue
      f.x = bn.x + f.ox
      f.y = bn.y + f.oy
      if (f.x < -20) { f.ox += W + 40; f.x += W + 40; f.item.x = f.ox - f.half }
      else if (f.x > W + 20) { f.ox -= W + 40; f.x -= W + 40; f.item.x = f.ox - f.half }
      var cx = Math.floor(f.x / cell)
      if (cx < 0) cx = 0
      else if (cx >= gw) cx = gw - 1
      var gone = false
      for (k = 0; k < nl && !gone; k++) {
        // into a pine's boughs: caught, or it finds a way through
        var T2 = live[k], tdx = f.x - T2.x
        if (tdx < 0) tdx = -tdx
        if (tdx > T2.hw) continue
        var up = (f.y - T2.top) / T2.span
        if (up <= 0 || up >= 1 || tdx > T2.hw * up) continue
        if (f.tk !== T2.id) {
          if (Math.random() < (f.fg ? 0.25 : 0.6)) { T2.load += f.area * S.keff; gone = true }
          else f.tk = T2.id
        }
        break
      }
      if (gone) {
        // caught
      } else if (f.y >= H - h[cx] * cellY) {
        depositGround(cx, f.area * S.keff, clamp(Math.round(f.half * 3 / cell), 2, 5), true)
        gone = true
      } else {
        var cy = Math.floor(f.y / cellY)
        if (cy !== f.cy && cy >= f.aim) {
          // every row since the last look: at 60 Hz a flake can cross more than one
          var stick = false
          for (var ry = f.cy < 0 ? cy : f.cy + 1; ry <= cy && !gone && !stick; ry++) {
            var id = map[ry * gw + cx]
            if (id > nb) {
              // a ledge still forming takes it; a finished one lets it by
              var P = plats[id - nb - 1]
              if (!P.solid && P.frac <= S.open) { P.fill += f.area * fillGain / P.need; gone = true }
            } else if (id && restsOn(cx, ry) >= 0) {
              // on the top of a letter or the edge of a window: here it stays
              boxAdd(id - 1, f.area * S.keff, f.x / cell, ry + 0.4, Math.max(0.9, f.half * 1.3 / cell))
              if (ry < cy) f.y = (ry + 0.5) * cellY
              stick = true
            }
          }
          f.cy = cy
          if (stick) {
            S.landed++; S.flakeTime += clock - f.since
            f.stuck = 1.6
            continue
          }
        }
      }
      if (gone) {
        S.landed++; S.flakeTime += clock - f.since
        if (S.active > target) { f.on = false; S.active--; f.item.visible = false }
        else refall(f)
      }
    }

    stepClumps(dt, wind)

    // packed sections whose time is up
    var pend = S.pending
    for (i = pend.length - 1; i >= 0; i--) {
      var pj = pend[i]
      if (S.bDue[pj] === 0) { pend.splice(i, 1); continue }
      if (clock >= S.bDue[pj] && 1 - S.bY1[pj] / gh <= S.open) { giveWay(pj, (Math.random() - 0.5) * 30); pend.splice(i, 1) }
    }

    // The pile lies as it fell. Only a slide moves it: slow to start, then all at once.
    var sl = S.slide
    if (sl) {
      var u0 = sl.t / sl.dur
      sl.t = Math.min(sl.dur, sl.t + dt)
      var u1 = sl.t / sl.dur, part = u1 * u1 * (3 - 2 * u1) - u0 * u0 * (3 - 2 * u0)
      for (k = 0; k < sl.d.length; k++) {
        var nh = h[sl.a + k] + sl.d[k] * part
        h[sl.a + k] = nh < 0 ? 0 : nh
      }
      S.groundDirty = true
      if (sl.t >= sl.dur) S.slide = null
    }

    if (S.chars.length) stepChars(dt)
    if (app.interactive && S.mean > 1.2) stepGems(dt, wind)
    if (S.flags.length) stepFlags()

    if (now - S.checkAt > 500) {
      S.checkAt = now
      var sum = 0
      for (x = 0; x < gw; x++) sum += h[x]
      S.mean = sum / gw
      // a slope that has got too steep lets go
      if (!S.slide) {
        var worst = steep * 4, at = -1
        for (x = 0; x < gw - 4; x++) {
          var drop = h[x] - h[x + 4]
          if (drop < 0) drop = -drop
          if (drop > worst) { worst = drop; at = x }
        }
        if (at >= 0) startSlide(at + 2)
      }
      // Nothing gives way in the first half of the quiet start: snow only gathers.
      // Then the level opens from the bottom up.
      S.open = clamp(ramp * 2 - 1, 0, 1)
      for (i = 0; i < plats.length; i++) {
        var Q = plats[i]
        Q.buried = Q.top > groundY((Q.xa + Q.xb) / 2) - 8
        if (Q.box < 0 && !Q.solid && S.open > 0 && Q.frac <= S.open) {
          Q.fill += 0.5 * speed * app.warp / 60
          if (Q.fill >= 1) { Q.fill = 1; Q.solid = true }
        }
        // a ledge shows once there is a fair bed of snow, and thickens from there
        Q.snow.fill = Q.buried ? 0 : clamp((Q.fill - 0.35) / 0.65, 0, 1)
        if (Q.item) Q.item.opacity = Q.buried ? 0 : Math.min(1, Q.fill) * 0.85
      }
      // A pine sprouts where there is snow for it and stays where it rooted: the
      // snow rises around it until it is buried, and another comes up somewhere
      // else later. It only moves if the ground falls away from under it.
      for (i = 0; i < S.trees.length; i++) {
        var T = S.trees[i], tg = groundY(T.x)
        if (!T.planted) {
          if (H - tg > 14 && clock >= T.at) {
            T.planted = true; T.y = tg + 5; T.since = clock; T.load = 0
            T.item.x = T.x; T.item.y = T.y; T.item.up = true
          }
        } else if (tg > T.y - 3) {
          T.y = tg + 5; T.item.y = T.y
        } else if (tg < T.y - 112 * T.item.size - 4) {
          T.planted = false; T.item.up = false
          T.at = clock + 12 + Math.random() * 40
          T.x = 40 + Math.random() * (W - 80)
        }
      }
      // a player who is already at it need not wait for the pile
      if (app.interactive)
        for (i = 0; i < 3; i++) {
          var PY = S.players[i]
          if (PY.joined && !PY.c && clock >= PY.at && (S.mean > 1.2 || (i ? PY.keyAt > 0 : S.pointerAt > 0))) spawn(i)
        }
      if (app.interactive && S.mean > 1.2 && clock >= S.nextSpawn) {
        var balls = 0
        for (i = 0; i < S.chars.length; i++) if (S.chars[i].kind === "ball") balls++
        if (balls < S.maxBalls && S.chars.length < S.maxBalls + 4 && spawn()) S.nextSpawn = clock + 1 + Math.random() * 2.5
        else S.nextSpawn = clock + 1.5
      }
      if (app.test && now - S.logAt > 5000) {
        S.logAt = now
        var solid = 0, men = 0, gone = 0, frosting = 0
        for (i = 0; i < plats.length; i++) if (plats[i].solid) solid++
        for (i = 0; i < S.chars.length; i++) if (S.chars[i].kind === "man") men++
        for (i = 0; i < nb; i++) { if (S.bSt[i] === 2) gone++; else if (S.bSt[i] === 0 && S.bM[i] > 0) frosting++ }
        console.log("snow t=" + clock.toFixed(0) + " mean=" + S.mean.toFixed(1) + " platforms=" + solid + "/" + np +
          " sections frosting=" + frosting + " gone=" + gone + "/" + nb + " balls=" + (S.chars.length - men) + " men=" + men + " players=" +
          S.players.map(function(p) { return p.c ? p.c.kind + "@" + Math.round(p.c.x) : (p.joined ? "wait" : "-") }).join("/") + " gems=" + S.gems.filter(function(g) { return g.on }).length + " flags=" + S.flags.map(function(F) { return F.pl + "@" + Math.round(F.y) }).join(",") + " planted=" + S.planted + " stomps=" + S.stomps + " cracks=" + S.cracks + " splats=" + S.splats + " slides=" + S.slides + " pines=" + S.trees.map(function(T) { return T.planted ? (T.load / T.cap).toFixed(1) : "-" }).join("/") + " landed=" + S.landed)
      }
    }

    if (S.groundDirty && now - S.groundAt >= (S.slide ? 30 : 90)) { S.groundDirty = false; S.groundAt = now; groundCanvas.requestPaint() }
    if ((S.ops.length || S.going.length) && now - S.stateAt >= 120) {
      S.stateAt = now
      // what is giving way crumbles over a second or so
      for (i = S.going.length - 1; i >= 0; i--) {
        var G = S.going[i]
        G.g += 0.12
        S.ops.push(G.g < 1.05 ? 3 : 4, G.j, 0.12, 0, 0)
        if (G.g >= 1.05) S.going.splice(i, 1)
      }
      touched = true
      stateCanvas.requestPaint()
    }
  }

  FrameAnimation {
    running: scene.ready
    onTriggered: scene.step(Math.min(0.05, frameTime))
  }

  Rectangle { anchors.fill: parent; color: "black"; visible: opacity > 0.002; opacity: scene.dim }

  // The screen itself, turning to snow section by section.
  Image { id: shotImg; visible: false; cache: false; source: scene.info && scene.info.shot ? "file://" + scene.info.shot : "" }
  Image { id: fogImg; visible: false; cache: false; smooth: true; source: scene.hasShot ? "file://" + scene.info.fog : "" }
  Image { id: plainImg; visible: false; cache: false; smooth: true; source: scene.info && scene.info.backdrop ? "file://" + scene.info.backdrop : "" }
  Canvas {
    id: stateCanvas
    width: scene.gw
    height: scene.gh
    property bool wiped: false
    onPaint: {
      var ctx = getContext("2d"), S = scene.s
      if (!S) return
      if (!wiped) { ctx.fillStyle = "#000000"; ctx.fillRect(0, 0, width, height); wiped = true }
      // ops, five numbers each: 0 a hump where something landed (x, y, r, strength),
      // 1 an even dusting of section j, 2 section j packed solid, 3 section j
      // going (a step at a time), 4 section j gone
      var ops = S.ops
      for (var k = 0; k < ops.length; k += 5) {
        var kind = ops[k]
        if (kind === 0) {
          var x = ops[k + 1], y = ops[k + 2], r = ops[k + 3], a = ops[k + 4]
          ctx.globalCompositeOperation = "lighter"
          ctx.fillStyle = "rgba(255,0,0," + (a * 0.55).toFixed(3) + ")"
          ctx.beginPath(); ctx.arc(x, y, r, 0, 6.2832); ctx.fill()
          ctx.fillStyle = "rgba(255,0,0," + Math.min(1, a * 0.9).toFixed(3) + ")"
          ctx.beginPath(); ctx.arc(x, y, r * 0.45, 0, 6.2832); ctx.fill()
          continue
        }
        var j = ops[k + 1]
        var bx = S.bX0[j] - 0.5, by = S.bY0[j] - 0.5, bw = S.bX1[j] - S.bX0[j] + 2, bh = S.bY1[j] - S.bY0[j] + 2
        if (kind === 1) {
          ctx.globalCompositeOperation = "lighter"
          ctx.fillStyle = "rgba(255,0,0," + Math.min(1, ops[k + 2]).toFixed(3) + ")"
        } else if (kind === 3) {
          ctx.globalCompositeOperation = "lighter"
          ctx.fillStyle = "rgba(0,255,0," + ops[k + 2].toFixed(3) + ")"
        } else {
          ctx.globalCompositeOperation = "source-over"
          ctx.fillStyle = kind === 2 ? "#ff0000" : "#00ff00"
        }
        ctx.fillRect(bx, by, bw, bh)
      }
      ctx.globalCompositeOperation = "source-over"
      S.ops = []
    }
  }
  ShaderEffectSource { id: stateSrc; sourceItem: stateCanvas; hideSource: true; smooth: true }
  // The capture and its painted-out copy at one pixel a cell, for `inked`: read
  // once, then let go.
  Canvas {
    id: lookCanvas
    width: scene.gw
    height: scene.gh
    opacity: 0
    visible: scene.ready && scene.hasShot
    readonly property string shotUrl: scene.hasShot ? "file://" + scene.info.shot : ""
    readonly property string plainUrl: scene.hasShot ? "file://" + scene.info.backdrop : ""
    onVisibleChanged: if (visible) { loadImage(shotUrl); loadImage(plainUrl); requestPaint() }
    onImageLoaded: requestPaint()
    onPaint: {
      var S = scene.s
      if (!S || S.small || !isImageLoaded(shotUrl) || !isImageLoaded(plainUrl)) return
      var ctx = getContext("2d")
      // On a scaled display getImageData counts device pixels while drawing counts
      // logical ones. Measure the ratio (scales come in 120ths) and draw smaller by it.
      ctx.fillStyle = "#000000"; ctx.fillRect(0, 0, width, height)
      ctx.fillStyle = "#ffffff"; ctx.fillRect(0, 0, width / 2, 4)
      var line = ctx.getImageData(0, 1, width * 4, 1).data, lit = 0
      while (lit < width * 4 && line[lit * 4] > 127) lit++
      var k = Math.max(0.25, Math.round(lit / (width / 2) * 120) / 120)
      ctx.drawImage(shotUrl, 0, 0, width / k, height / k)
      var a = ctx.getImageData(0, 0, width, height).data
      ctx.drawImage(plainUrl, 0, 0, width / k, height / k)
      S.bare = ctx.getImageData(0, 0, width, height).data
      S.small = a
      unloadImage(shotUrl)
      unloadImage(plainUrl)
    }
  }
  ShaderEffect {
    anchors.fill: parent
    visible: (scene.touched || veil > 0) && scene.hasShot && shotImg.status === Image.Ready && plainImg.status === Image.Ready
    property variant shot: shotImg
    property variant plain: plainImg
    property variant state: stateSrc
    property variant fog: fogImg
    property real veil: scene.app ? scene.app.veil : 0
    property real dim: scene.dim
    property vector2d size: Qt.vector2d(width, height)
    fragmentShader: Qt.resolvedUrl("shaders/frost.frag.qsb")
  }

  // Without a capture (or one that would not load) there is nothing to blur: plain
  // dark closes in instead.
  Rectangle { anchors.fill: parent; visible: !scene.hasShot || shotImg.status === Image.Error || plainImg.status === Image.Error || fogImg.status === Image.Error; color: "#0a0d12"; opacity: scene.app ? scene.app.veil : 0 }

  Item { id: backLayer; anchors.fill: parent }
  Item { id: treeLayer; anchors.fill: parent }
  // the dark body under each platform's snow
  Item { id: slabLayer; anchors.fill: parent }

  Component { id: bandComp; Item {} }

  Component {
    id: flakeComp
    Rectangle { radius: width / 2; color: "#dfe8f4"; visible: false; antialiasing: true }
  }

  Component {
    id: slabComp
    Rectangle {
      height: 11
      radius: 4
      opacity: 0
      gradient: Gradient {
        GradientStop { position: 0; color: "#1b2433" }
        GradientStop { position: 1; color: "#05070c" }
      }
    }
  }

  Component {
    id: clumpComp
    Rectangle { height: width; radius: width / 2; visible: false; antialiasing: true; color: "#dfe8f4"; opacity: 0.92 }
  }

  // A snowball: lit from above, specks that turn as it rolls, eyes that don't.
  Component {
    id: ballComp
    Item {
      id: ball
      property real r: 8
      property real rot: 0
      property real look: 0
      property real squash: 1
      property bool hero: false   // a player's snowball wears a cap
      property color cap: "#c2453b"
      width: r * 2
      height: r * 2
      visible: false
      transform: Scale { origin.x: ball.r; origin.y: ball.r * 2; yScale: ball.squash; xScale: 2 - ball.squash }
      Rectangle {
        anchors.fill: parent
        radius: ball.r
        antialiasing: true
        gradient: Gradient {
          GradientStop { position: 0; color: "#d2dbe7" }
          GradientStop { position: 1; color: "#5a677d" }
        }
      }
      Item {
        anchors.fill: parent
        rotation: ball.rot
        Rectangle { x: ball.r * 0.42; y: ball.r * 0.25; width: ball.r * 0.34; height: width; radius: width / 2; color: "#7a889e"; opacity: 0.75 }
        Rectangle { x: ball.r * 1.3; y: ball.r * 1.25; width: ball.r * 0.26; height: width; radius: width / 2; color: "#7a889e"; opacity: 0.75 }
        Rectangle { x: ball.r * 0.55; y: ball.r * 1.45; width: ball.r * 0.2; height: width; radius: width / 2; color: "#e6edf6"; opacity: 0.7 }
      }
      Rectangle {
        visible: ball.hero
        x: ball.r * 0.3
        y: -ball.r * 0.16
        width: ball.r * 1.4
        height: ball.r * 0.62
        radius: height / 2
        color: ball.cap
        antialiasing: true
      }
      Rectangle {
        visible: ball.hero
        x: ball.r * 0.82
        y: -ball.r * 0.42
        width: ball.r * 0.36
        height: width
        radius: width / 2
        color: "#e9e2d8"
        antialiasing: true
      }
      Repeater {
        model: 2
        Rectangle {
          required property int index
          width: Math.max(2, ball.r * 0.24)
          height: width * 1.25
          radius: width / 2
          color: "#12161d"
          x: ball.r + (index === 0 ? -1 : 1) * ball.r * 0.3 + ball.look * ball.r * 0.32 - width / 2
          y: ball.r * 0.62
        }
      }
    }
  }

  Component { id: manComp; Snowman {} }
  Component { id: gemComp; Crystal {} }
  Component { id: flagComp; Flag {} }

  // A pine with snow on its boughs, drawn from its foot.
  Component {
    id: treeComp
    Item {
      id: tree
      property real size: 1
      property bool up: false
      property real grow: up ? 1 : 0
      property real snow: 0      // 0 bare .. 1 boughs loaded
      property real sway: 0
      function shake() { swayAnim.restart() }
      SequentialAnimation {
        id: swayAnim
        NumberAnimation { target: tree; property: "sway"; to: 5; duration: 70 }
        NumberAnimation { target: tree; property: "sway"; to: -4; duration: 120 }
        NumberAnimation { target: tree; property: "sway"; to: 2.5; duration: 130 }
        NumberAnimation { target: tree; property: "sway"; to: 0; duration: 160 }
      }
      Behavior on grow { NumberAnimation { duration: 5000; easing.type: Easing.OutCubic } }
      width: 1
      height: 1
      visible: grow > 0.01
      transform: [
        Scale { xScale: tree.size * (0.5 + 0.5 * tree.grow); yScale: tree.size * tree.grow },
        Rotation { angle: tree.sway }
      ]
      Canvas {
        property int lvl: Math.round(tree.snow * 6)
        onLvlChanged: requestPaint()
        x: -40
        y: -112
        width: 80
        height: 112
        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          ctx.fillStyle = "#231b16"
          ctx.fillRect(36, 92, 8, 20)
          var tiers = [[40, 4, 22, 44], [40, 28, 31, 72], [40, 54, 39, 98]]
          for (var i = 0; i < 3; i++) {
            var cx = tiers[i][0], top = tiers[i][1], half = tiers[i][2], base = tiers[i][3]
            ctx.fillStyle = i === 0 ? "#1c3a37" : (i === 1 ? "#18322f" : "#132a28")
            ctx.beginPath(); ctx.moveTo(cx, top); ctx.lineTo(cx + half, base); ctx.lineTo(cx - half, base); ctx.closePath(); ctx.fill()
            // snow lying on the bough, as much as it has caught
            var m = (base - top) * (0.12 + 0.56 * lvl / 6), e = half * m / (base - top)
            ctx.fillStyle = "rgba(214,225,240,0.92)"
            ctx.beginPath()
            ctx.moveTo(cx, top)
            ctx.lineTo(cx + e, top + m)
            ctx.quadraticCurveTo(cx + e * 0.54, top + m * 0.72, cx + e * 0.17, top + m * 0.95)
            ctx.quadraticCurveTo(cx - e * 0.26, top + m * 0.6, cx - e * 0.65, top + m * 0.9)
            ctx.lineTo(cx - e, top + m)
            ctx.closePath(); ctx.fill()
          }
        }
      }
    }
  }

  // The pile's silhouette, one pixel a cell; the shader turns it into shaded snow.
  Canvas {
    id: groundCanvas
    width: scene.gw
    height: scene.gh
    property real peak: 0    // the highest snow, in cells
    onPaint: {
      var ctx = getContext("2d"), S = scene.s
      ctx.clearRect(0, 0, width, height)
      if (!S) return
      var h = S.h, n = scene.gw, most = 0
      ctx.fillStyle = "#ffffff"
      ctx.beginPath()
      ctx.moveTo(0, height + 2)
      ctx.lineTo(0, height - h[0])
      // drawn a touch rounder than it is stored, so single columns never show as teeth
      for (var x = 0; x < n; x++) {
        if (h[x] > most) most = h[x]
        ctx.lineTo(x + 0.5, height - (h[x > 0 ? x - 1 : 0] + 2 * h[x] + h[x < n - 1 ? x + 1 : x]) * 0.25)
      }
      ctx.lineTo(width, height - h[n - 1])
      ctx.lineTo(width, height + 2)
      ctx.closePath()
      ctx.fill()
      peak = most
    }
  }
  ShaderEffectSource { id: groundSrc; sourceItem: groundCanvas; hideSource: true; smooth: true }

  // Snow lying on the platforms, each its own small patch.
  Item { id: ledgeLayer; anchors.fill: parent }
  Component {
    id: ledgeComp
    ShaderEffect {
      height: 22
      visible: fill > 0
      property real fill: 0
      property real seed: 0
      property real time: 0
      property real bright: 0.9
      property vector2d texel: Qt.vector2d(0, 0)
      property vector2d size: Qt.vector2d(width, height)
      property real from: 0
      property variant ground: groundSrc
      fragmentShader: Qt.resolvedUrl("shaders/snow.frag.qsb")
    }
  }

  // Only as tall as the pile is.
  ShaderEffect {
    y: Math.max(0, Math.floor(scene.height - (groundCanvas.peak + 3) * scene.height / scene.gh))
    width: parent.width
    height: parent.height - y
    visible: groundCanvas.peak > 0
    property real fill: -1
    property real seed: 0
    property variant ground: groundSrc
    property real time: scene.clock
    property real bright: 0.9
    property vector2d texel: Qt.vector2d(1 / scene.gw, 1 / scene.gh)
    property vector2d size: Qt.vector2d(scene.width, scene.height)
    property real from: y / Math.max(1, scene.height)
    fragmentShader: Qt.resolvedUrl("shaders/snow.frag.qsb")
  }

  Item { id: clumpLayer; anchors.fill: parent }
  Item { id: flagLayer; anchors.fill: parent }
  Item { id: gemLayer; anchors.fill: parent }
  Item { id: actorLayer; anchors.fill: parent }
  Item { id: frontLayer; anchors.fill: parent }
}
