// Ants. One scout finds the writing; the more is found, the more come. Each piece of a
// word is cut out of the picture of the desktop, carried to the nest and never seen again.
// Where it was, the desktop is left without it.

var TONES = { black: ["#16130f", "#3a322a"], red: ["#5a1c10", "#a2432a"], ghost: ["#9fb4c4", "#e6f0f6"] }
var ants = [], bits = [], waiting = [], crumbs = [], trail = null, tw = 0, th = 0, nest = null, home = 0, flash = 0
var size, tones, across

function start() {
  size = 2.1 * w.settings.size / 100 * clamp(w.height / 1000, 0.8, 1.6)
  tones = TONES[w.settings.kind]
  nest = { x: w.width * random(0.12, 0.88), y: w.height - 4 }
  // every word in pieces an ant can carry
  if (w.settings.hungry) w.words.forEach(function (q) {
    var n = Math.max(1, Math.round(q.w / 16)), m = Math.max(1, Math.round(q.h / 16))
    if (q.w * q.h > 60000) return                 // a picture or a panel, not a word
    // what stands out is not always writing: leave the edges of windows where they are
    if (w.windows.some(function (v) {
      var meets = q.x - 6 < v.x + v.w && q.x + q.w + 6 > v.x && q.y - 6 < v.y + v.h && q.y + q.h + 6 > v.y
      return meets && (q.x - 6 < v.x || q.y - 6 < v.y || q.x + q.w + 6 > v.x + v.w || q.y + q.h + 6 > v.y + v.h)
    })) return
    for (var i = 0; i < n; i++) for (var j = 0; j < m; j++)
      bits.push({ x: q.x + q.w * i / n, y: q.y + q.h * j / m, w: q.w / n, h: q.h / m, state: 0 })
  })
  waiting = bits.slice()
  if (w.settings.trails) { across = 12; tw = Math.ceil(w.width / across); th = Math.ceil(w.height / across); trail = new Float32Array(tw * th) }
}

function ant() { return { x: nest.x + random(-14, 14), y: nest.y, turn: -Math.PI / 2 + random(-0.8, 0.8), legs: random(6), goal: null, load: null, pace: random(0.8, 1.25), rest: 0, fling: 0, fx: 0, fy: 0 } }

// The nearest piece still there, out of a handful picked at random: nobody searches them all.
function find(a) {
  var best = null, far = 1e9, i, k, b, d
  for (i = 0; i < crumbs.length; i++) { d = Math.hypot(crumbs[i].x - a.x, crumbs[i].y - a.y) * 0.3; if (d < far && crumbs[i].left > crumbs[i].asked) { far = d; best = crumbs[i] } }
  for (i = 0; i < 24 && waiting.length; i++) {
    k = Math.floor(random(waiting.length)); b = waiting[k]
    // the ones near the nest first
    d = Math.hypot(b.x - a.x, b.y - a.y) + Math.hypot(b.x - nest.x, b.y - nest.y) * 0.5
    if (d < far) { far = d; best = b; best.at = k }
  }
  if (!best) return null
  if (best.left !== undefined) { best.asked++; return best }
  var last = waiting.pop()
  if (best.at < waiting.length) { waiting[best.at] = last; last.at = best.at }
  else if (last !== best) waiting.push(last)
  return best
}

function steer(a, x, y, dt) {
  var want = Math.atan2(y - a.y, x - a.x) + Math.sin(w.time * 3 * a.pace + a.legs) * 0.5
  var off = Math.atan2(Math.sin(want - a.turn), Math.cos(want - a.turn))
  a.turn += clamp(off, -5 * dt, 5 * dt)
}

function frame(dt) {
  var t = w.takeover, i, a, b
  // one at first, a few that it told, then everybody: that part follows the takeover
  var want = Math.round(1 + w.settings.colony * clamp(Math.pow(t * 2.2, 1.6), 0, 1))
  if (w.playing) want = Math.max(want, Math.min(w.settings.colony, 25))
  if (ants.length < want && random() < dt * 6) ants.push(ant())

  // what has been carried off
  for (i = 0; i < bits.length; i++) if (bits[i].state > 0) {
    b = bits[i]
    draw.wipe(b.x - 3, b.y - 4, b.w + 6, b.h + 9)
  }

  if (trail) {
    for (i = 0; i < trail.length; i++) if (trail[i] > 0.02) {
      trail[i] *= 1 - 0.06 * dt
      draw.circle((i % tw + 0.5 + Math.sin(i * 12.9) * 0.45) * across, (Math.floor(i / tw) + 0.5 + Math.sin(i * 78.2) * 0.45) * across, 1.4, tones[1], Math.min(0.35, trail[i] * 0.12))
    } else trail[i] = 0
  }

  // the nest grows with what is brought home
  var hill = 10 + Math.min(70, Math.sqrt(home) * 2.4)
  for (i = 3; i >= 0; i--) draw.shape(mound(hill * (1 + i * 0.28), hill * (0.72 - i * 0.14)), ["#5b4632", "#4d3a29", "#402f21", "#33251a"][i], 1)
  draw.circle(nest.x, nest.y - hill * 0.66, 3 + hill * 0.05, "#120c08")

  crumbs = crumbs.filter(function (c) { return c.left > 0 })
  crumbs.forEach(function (c) { draw.circle(c.x, c.y, 2 + c.left * 0.55, "#d9b071"); draw.circle(c.x - 1, c.y - 1, 1 + c.left * 0.3, "#f0d6a0") })

  for (i = 0; i < ants.length; i++) { a = ants[i]; move(a, dt); show(a) }
  flash = Math.max(0, flash - dt * 3)
  if (flash > 0) draw.ring(w.mouse.x, w.mouse.y, 30 + (1 - flash) * 150, 3, "#ffffff", flash * 0.25)
}

function mound(wide, high) {
  var p = [nest.x - wide, w.height + 2]
  for (var k = 0; k <= 12; k++) { var g = Math.PI * (1 - k / 12); p.push(nest.x + Math.cos(g) * wide, w.height - Math.pow(Math.sin(g), 1.3) * high) }
  p.push(nest.x + wide, w.height + 2)
  return p
}

function move(a, dt) {
  if (a.fling > 0) { a.fling -= dt; a.x = clamp(a.x + a.fx * dt, 2, w.width - 2); a.y = clamp(a.y + a.fy * dt, 2, w.height - 2); a.turn += 14 * dt; a.fx *= 1 - 2 * dt; a.fy *= 1 - 2 * dt; return }
  if (a.rest > 0) { a.rest -= dt; return }
  var speed = 62 * a.pace * Math.sqrt(size / 2.1) * (a.load ? 0.7 : 1)
  if (a.load) {
    steer(a, nest.x, nest.y - 8, dt)
    if (trail) { var q = Math.floor(a.y / across) * tw + Math.floor(a.x / across); if (q >= 0 && q < trail.length) trail[q] = Math.min(4, trail[q] + dt * 3) }
    if (Math.hypot(a.x - nest.x, a.y - nest.y) < 16) { a.load = null; home++; a.turn += Math.PI; a.goal = null }
  } else {
    if (!a.goal && random() < dt * 2) a.goal = find(a)
    if (a.goal) {
      var gx = a.goal.w ? a.goal.x + a.goal.w / 2 : a.goal.x, gy = a.goal.h ? a.goal.y + a.goal.h / 2 : a.goal.y
      steer(a, gx, gy, dt)
      if (Math.hypot(a.x - gx, a.y - gy) < 9) {
        a.rest = random(0.3, 1.1)
        if (a.goal.w) { a.goal.state = 1; a.load = a.goal } else { a.goal.asked--; if (a.goal.left > 0) { a.goal.left--; a.load = { crumb: true } } }
        a.goal = null
      }
    } else a.turn += (noise(w.time * 0.7 + a.legs * 20, a.pace * 50) - 0.5) * 7 * dt
  }
  a.x += Math.cos(a.turn) * speed * dt; a.y += Math.sin(a.turn) * speed * dt
  if (a.x < 4 || a.x > w.width - 4 || a.y < 4 || a.y > w.height - 2) { a.x = clamp(a.x, 4, w.width - 4); a.y = clamp(a.y, 4, w.height - 2); a.turn += Math.PI * 0.7 }
  a.legs += speed * dt * 0.35 / Math.sqrt(size)
}

function show(a) {
  draw.at(a.x, a.y, a.turn, size, function () {
    for (var k = -1; k <= 1; k++) {
      var s = Math.sin(a.legs * 3 + k * 2) * 0.9
      draw.line(k * 1.1, 0, k * 2.2 + s, 2.9, 0.32, tones[0]); draw.line(k * 1.1, 0, k * 2.2 - s, -2.9, 0.32, tones[0])
    }
    draw.circle(-2.7, 0, 1.55, tones[0]); draw.circle(-3, -0.4, 0.7, tones[1], 0.7)
    draw.circle(0, 0, 0.95, tones[0]); draw.circle(2, 0, 1.15, tones[0])
    draw.line(2.7, 0.4, 4.2, 1.3, 0.25, tones[0]); draw.line(2.7, -0.4, 4.2, -1.3, 0.25, tones[0])
  })
  if (!a.load) return
  var hx = a.x + Math.cos(a.turn) * 5 * size, hy = a.y + Math.sin(a.turn) * 5 * size
  if (a.load.crumb) draw.circle(hx, hy, 2.4, "#e5c187")
  else { var b = a.load; draw.screen(b.x, b.y, b.w, b.h, hx - b.w / 2, hy - b.h / 2, b.w, b.h, 1, a.turn * 0.2) }
}

function press(x, y, button) {
  if (button === 0) { if (crumbs.length < 30) crumbs.push({ x: x, y: y, left: 12, asked: 0 }); return }
  flash = 1
  ants.forEach(function (a) { var d = Math.hypot(a.x - x, a.y - y); if (d < 190) { a.fling = random(0.5, 1); a.fx = (a.x - x) / (d + 5) * 620; a.fy = (a.y - y) / (d + 5) * 620; if (a.goal && a.goal.w) waiting.push(a.goal); else if (a.goal) a.goal.asked--; a.goal = null } })
}
