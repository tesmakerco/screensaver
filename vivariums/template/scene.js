// A vivarium to start from. Everything here is yours to change.
// What is there to use: `w` (the world), `draw`, and random, pick, mix, clamp, noise, log, save.

var flies = [], blades = []

// Runs once. w.width, w.height and w.settings are ready.
function start() {
  for (var i = 0; i < w.settings.many; i++)
    flies.push({ x: random(w.width), y: random(w.height * 0.2, w.height), dx: 0, dy: 0, beat: random(10), slow: random(2, 5) })
  if (w.settings.grass)
    for (i = 0; i < w.width / 9; i++) blades.push({ x: i * 9 + random(-4, 4), tall: random(20, 90), lean: random(-12, 12) })
}

// Runs for every picture, about 60 times a second. dt is the time since the last one, in
// seconds: multiply every movement by it, so it goes as fast on every computer.
function frame(dt) {
  draw.clear("#070b14")
  draw.glow(w.width / 2, w.height * 1.1, w.width * 0.7, "#12324a", 0.5)

  var pace = w.settings.mood === "busy" ? 110 : 40
  flies.forEach(function (f, i) {
    // noise gives each one a path that wanders without jumping
    var turn = noise(w.time * 0.2 + i * 7, i) * 12
    f.dx = mix(f.dx, Math.cos(turn) * pace, dt * 2)
    f.dy = mix(f.dy, Math.sin(turn) * pace, dt * 2)
    if (w.playing && w.mouse.here) {          // someone is here: come and look
      f.dx += (w.mouse.x - f.x) * dt * 0.8
      f.dy += (w.mouse.y - f.y) * dt * 0.8
    }
    f.x = clamp(f.x + f.dx * dt, 0, w.width)
    f.y = clamp(f.y + f.dy * dt, 0, w.height)
    var bright = Math.pow(0.5 + 0.5 * Math.sin(w.time * 6.28 / f.slow + f.beat), 3)
    draw.glow(f.x, f.y, 26, w.settings.glow, bright * 0.55)
    draw.circle(f.x, f.y, 1.6, w.settings.glow, 0.25 + bright * 0.75)
  })

  blades.forEach(function (b) {
    var sway = Math.sin(w.time * 0.8 + b.x * 0.01) * 5
    draw.shape([b.x - 3, w.height, b.x + 3, w.height, b.x + b.lean + sway, w.height - b.tall], "#0c1f18")
  })
}

// Only if it can be played. button: 0 left, 1 right.
function press(x, y, button) {
  flies.forEach(function (f) {
    var gx = f.x - x, gy = f.y - y, far = Math.max(20, Math.sqrt(gx * gx + gy * gy))
    f.dx += gx / far * 30000 / far
    f.dy += gy / far * 30000 / far
  })
}
