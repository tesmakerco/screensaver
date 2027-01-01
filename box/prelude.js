// What every scene.js finds ready: `w` (the world), `draw`, and a few helpers.
// Runs inside the box before scene.js. `host` is the C++ side; only the functions
// below ever touch it, and a scene cannot reach it.
(function (host, G) {
  "use strict"
  var w = { width: 0, height: 0, time: 0, takeover: 0, canPlay: false, playing: false, mouse: { x: -1, y: -1, down: false, here: false }, keys: {},
    settings: {}, words: [], windows: [], videos: [], saved: null, screen: { number: 0, count: 1, main: true } }
  var buf = new Float32Array(65536), n = 0, LIMIT = 4000000
  var a = 1, b = 0, c = 0, d = 1, e = 0, f = 0, size = 1     // where `draw.at` has moved to
  var tones = {}, count = 0, words = {}
  var dusk = 0      // how dark a quiet start has made the desktop underneath by now

  // Every scene number passes here once. One that is not a number would
  // otherwise draw nothing and say nothing.
  function num(v, what) {
    if (typeof v === "number" && v - v === 0) return v
    throw new Error(what + " got " + String(v) + " where it needs a number")
  }
  function room(k) {
    if (n + k <= buf.length) return true
    if (buf.length >= LIMIT) throw new Error("too much drawn in one frame")
    var more = new Float32Array(Math.min(LIMIT, Math.max(buf.length * 2, n + k))); more.set(buf); buf = more
    return true
  }
  function tone(v) {
    if (Array.isArray(v)) return v
    var t = tones[v]
    if (t) return t
    var m = /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.exec(v)
    if (!m) throw new Error("a colour looks like \"#ff8800\", not " + JSON.stringify(v))
    var s = m[1]
    if (s.length === 3) s = s[0] + s[0] + s[1] + s[1] + s[2] + s[2]
    t = [parseInt(s.substr(0, 2), 16) / 255, parseInt(s.substr(2, 2), 16) / 255, parseInt(s.substr(4, 2), 16) / 255, s.length === 8 ? parseInt(s.substr(6, 2), 16) / 255 : 1]
    if (++count > 5000) { tones = {}; count = 0 }
    return tones[v] = t
  }
  function paint(color, alpha) {
    var t = tone(color), q = alpha === undefined ? 1 : num(alpha, "the see-through part")
    q = (t.length > 3 ? t[3] : 1) * (q < 0 ? 0 : q > 1 ? 1 : q)
    buf[n++] = t[0]; buf[n++] = t[1]; buf[n++] = t[2]; buf[n++] = q
  }
  function put(x, y) { buf[n++] = a * x + c * y + e; buf[n++] = b * x + d * y + f }
  function round(op, x, y, r, color, alpha, more) {
    num(x, "x"); num(y, "y"); num(r, "the radius")
    if (r <= 0) return
    room(9); buf[n++] = op; put(x, y); buf[n++] = r * size; buf[n++] = more === undefined ? 0 : more * size; paint(color, alpha)
  }
  function poly(pts, soft, color, alpha) {
    var k = pts.length >> 1
    if (k < 3) return
    if (k > 400) throw new Error("a shape has at most 400 corners")
    room(7 + k * 2); buf[n++] = 1; buf[n++] = k; buf[n++] = soft; paint(color, alpha)
    for (var i = 0; i < k; i++) { num(pts[i * 2], "a corner"); num(pts[i * 2 + 1], "a corner"); put(pts[i * 2], pts[i * 2 + 1]) }
  }
  function picture(id, sx, sy, sw, sh, x, y, wide, high, alpha, turn, smooth) {
    num(x, "x"); num(y, "y"); num(wide, "the width"); num(high, "the height")
    var q = alpha === undefined ? 1 : num(alpha, "the see-through part")
    if (q <= 0 || id < 0) return
    room(16); buf[n++] = 6; buf[n++] = id; buf[n++] = sx; buf[n++] = sy; buf[n++] = sw; buf[n++] = sh; buf[n++] = q > 1 ? 1 : q; buf[n++] = smooth === false ? 0 : 1
    var mx = x + wide / 2, my = y + high / 2, co = Math.cos(turn || 0), si = Math.sin(turn || 0), p = [-1, -1, 1, -1, 1, 1, -1, 1]
    for (var i = 0; i < 8; i += 2) { var u = p[i] * wide / 2, v = p[i + 1] * high / 2; put(mx + u * co - v * si, my + u * si + v * co) }
  }

  function desktop(wiped, sx, sy, sw, sh, x, y, wide, high, alpha, turn) {
    var got = host.screen(wiped)
    if (got[0] < 0) return
    var kx = got[1] / w.width, ky = got[2] / w.height
    if (wide === undefined) wide = sw
    if (high === undefined) high = sh
    // As dark as the desktop around it: black first, then the picture with less of itself.
    if (dusk > 0) {
      num(x, "x"); num(y, "y"); num(wide, "the width"); num(high, "the height")
      var q = alpha === undefined ? 1 : Math.max(0, Math.min(1, num(alpha, "the see-through part"))), left = q * (1 - dusk)
      var mx = x + wide / 2, my = y + high / 2, ux = Math.cos(turn || 0) * wide / 2, uy = Math.sin(turn || 0) * wide / 2, vx = -Math.sin(turn || 0) * high / 2, vy = Math.cos(turn || 0) * high / 2
      if (q > 0) poly([mx - ux - vx, my - uy - vy, mx + ux - vx, my + uy - vy, mx + ux + vx, my + uy + vy, mx - ux + vx, my - uy + vy], 0, "#000000", 1 - (1 - q) / (1 - left))
      alpha = left
    }
    picture(got[0], num(sx, "sx") * kx, num(sy, "sy") * ky, num(sw, "sw") * kx, num(sh, "sh") * ky, x, y, wide, high, alpha, turn, sw > 2 || sh > 2)
  }

  var draw = {
    // Fill the whole screen.
    clear: function (color, alpha) { var k = [a, b, c, d, e, f]; a = d = 1; b = c = e = f = 0; poly([0, 0, w.width, 0, w.width, w.height, 0, w.height], 0, color, alpha); a = k[0]; b = k[1]; c = k[2]; d = k[3]; e = k[4]; f = k[5] },
    rect: function (x, y, wide, high, color, alpha, corner) {
      num(x, "x"); num(y, "y"); num(wide, "the width"); num(high, "the height")
      if (wide <= 0 || high <= 0) return
      var r = Math.min(corner || 0, wide / 2, high / 2)
      if (r <= 0) { poly([x, y, x + wide, y, x + wide, y + high, x, y + high], (b || c) ? 1 : 0, color, alpha); return }
      var pts = [], k, i, g, steps = Math.max(2, Math.min(10, Math.round(r / 2)))
      for (k = 0; k < 4; k++) for (i = 0; i <= steps; i++) { g = Math.PI * (1 + k / 2 + i / steps / 2); pts.push((k === 0 || k === 3 ? x + r : x + wide - r) + Math.cos(g) * r, (k < 2 ? y + r : y + high - r) + Math.sin(g) * r) }
      poly(pts, 1, color, alpha)
    },
    circle: function (x, y, r, color, alpha) { round(3, x, y, r, color, alpha) },
    ring: function (x, y, r, thick, color, alpha) { round(5, x, y, r, color, alpha, num(thick, "the thickness")) },
    // Bright in the middle, nothing at the edge.
    glow: function (x, y, r, color, alpha) { round(4, x, y, r, color, alpha) },
    line: function (x1, y1, x2, y2, thick, color, alpha) {
      num(x1, "x1"); num(y1, "y1"); num(x2, "x2"); num(y2, "y2"); num(thick, "the thickness")
      room(10); buf[n++] = 2; put(x1, y1); put(x2, y2); buf[n++] = Math.max(0.1, thick) / 2 * size; paint(color, alpha)
    },
    // A line through many points: [x, y, x, y, ...].
    path: function (pts, thick, color, alpha, closed) {
      for (var i = 0; i + 3 < pts.length; i += 2) draw.line(pts[i], pts[i + 1], pts[i + 2], pts[i + 3], thick, color, alpha)
      if (closed && pts.length > 4) draw.line(pts[pts.length - 2], pts[pts.length - 1], pts[0], pts[1], thick, color, alpha)
    },
    // A filled shape through many corners: [x, y, x, y, ...].
    shape: function (pts, color, alpha) { poly(pts, 1, color, alpha) },
    // align: "left", "middle" or "right" of x; y is the middle of the line.
    text: function (what, x, y, high, color, alpha, align) {
      what = String(what); num(high, "the text size")
      if (!what) return
      var t = tone(color), px = Math.max(4, Math.min(600, Math.round(high * size)))
      var got = host.text(what.slice(0, 200), px, t[0], t[1], t[2]), wide = got[1] / size, tall = got[2] / size
      var left = align === "middle" ? x - wide / 2 : align === "right" ? x - wide : x
      picture(got[0], 0, 0, got[1], got[2], left, y - tall / 2, wide, tall, (alpha === undefined ? 1 : alpha) * (t.length > 3 ? t[3] : 1), 0)
      return wide
    },
    // A picture from this wallpaper's own folder: "fish.png".
    image: function (name, x, y, wide, high, alpha, turn) { var got = host.image(String(name)); picture(got[0], 0, 0, got[1], got[2], x, y, wide, high, alpha, turn) },
    // A piece of the desktop as it was (needs "sees": "picture"), put somewhere.
    screen: function (sx, sy, sw, sh, x, y, wide, high, alpha, turn) { desktop(false, sx, sy, sw, sh, x, y, wide, high, alpha, turn) },
    // The desktop as it would be with nothing written there: put it over a word and the word is gone.
    // Whole pixels, so that no seam shows where two of them meet.
    wipe: function (x, y, wide, high, alpha) {
      var l = Math.floor(num(x, "x")), t = Math.floor(num(y, "y")), r = Math.ceil(x + num(wide, "the width")), u = Math.ceil(y + num(high, "the height"))
      desktop(true, l, t, r - l, u - t, l, t, r - l, u - t, alpha, 0)
    },
    // A grid of your own pixels: data is a Uint8ClampedArray of red, green, blue, see-through.
    pixels: function (name, across, down, data, x, y, wide, high, smooth) {
      var got = host.pixels(String(name), across, down, data.buffer, data.byteOffset)
      picture(got, 0, 0, across, down, x, y, wide, high, 1, 0, smooth === true)
    },
    // Draw something moved, turned and resized: draw.at(x, y, turn, size, function () { ... })
    at: function (x, y, turn, by, what) {
      num(x, "x"); num(y, "y")
      var k = [a, b, c, d, e, f, size], co = Math.cos(turn || 0) * by, si = Math.sin(turn || 0) * by
      e = k[0] * x + k[2] * y + k[4]; f = k[1] * x + k[3] * y + k[5]
      a = k[0] * co + k[2] * si; b = k[1] * co + k[3] * si; c = k[2] * co - k[0] * si; d = k[3] * co - k[1] * si; size *= by
      try { what() } finally { a = k[0]; b = k[1]; c = k[2]; d = k[3]; e = k[4]; f = k[5]; size = k[6] }
    }
  }

  // ---- helpers
  var seed = host.seed() >>> 0 || 1
  function random(lo, hi) {
    seed = (seed + 0x6D2B79F5) >>> 0
    var t = Math.imul(seed ^ seed >>> 15, 1 | seed)
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t
    t = ((t ^ t >>> 14) >>> 0) / 4294967296
    return lo === undefined ? t : hi === undefined ? t * lo : lo + t * (hi - lo)
  }
  Math.random = function () { return random() }      // the same seed draws the same picture
  function grid(x, y) { var h = Math.imul(x, 374761393) + Math.imul(y, 668265263) | 0; h = Math.imul(h ^ h >>> 13, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967296 }
  function ease(t) { return t * t * (3 - 2 * t) }
  function mix(p, q, t) { return p + (q - p) * t }

  G.globalThis = G; G.w = w; G.draw = draw; G.random = random; G.mix = mix
  G.pick = function (list) { return list[Math.floor(random() * list.length)] }
  G.clamp = function (v, lo, hi) { return v < lo ? lo : v > hi ? hi : v }
  // Smooth hills and valleys, 0 to 1: nearby places give nearby values.
  G.noise = function (x, y) {
    y = y || 0
    var i = Math.floor(x), j = Math.floor(y), u = ease(x - i), v = ease(y - j)
    return mix(mix(grid(i, j), grid(i + 1, j), u), mix(grid(i, j + 1), grid(i + 1, j + 1), u), v)
  }
  G.log = function () { host.log(Array.prototype.map.call(arguments, function (v) { return typeof v === "object" ? JSON.stringify(v) : String(v) }).join(" ")) }
  // Kept for the next time this wallpaper comes up, in w.saved.
  G.save = function (what) { var s = JSON.stringify(what); if (s === undefined) throw new Error("save() needs something to save"); host.save(s) }

  function call(name, args) { var fn = G[name]; if (typeof fn === "function") return fn.apply(undefined, args) }
  return {
    begin: function (json) { var q = JSON.parse(json); for (var k in q) w[k] = q[k]; n = 0; call("start", []) },
    frame: function (dt, time, takeover, canPlay, playing) {
      w.time = time; w.takeover = takeover; w.canPlay = canPlay; w.playing = playing
      n = 0; a = d = size = 1; b = c = e = f = 0
      dusk = w.overDesktop ? Math.max(0, Math.min(1, takeover * 2 - 1)) : 0      // the same sum as in Box.qml and check.cpp
      call("frame", [dt])
      return n
    },
    buffer: function () { return buf.buffer },
    event: function (kind, p, q, r) {
      var m = w.mouse
      if (kind === "move") { m.x = p; m.y = q; m.here = true }
      else if (kind === "gone") { m.here = false; return }
      else if (kind === "press") { m.x = p; m.y = q; m.here = true; m.down = true }
      else if (kind === "release") { m.x = p; m.y = q; m.down = false }
      else if (kind === "key") w.keys[p] = q
      call(kind, kind === "wheel" ? [p] : kind === "key" ? [p, q] : [p, q, r])
    }
  }
})
