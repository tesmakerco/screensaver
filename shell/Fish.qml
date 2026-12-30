import QtQuick

// One tank creature, drawn about its centre, facing right (dir flips it).
// kind: 0 minnow, 1 hunter, 2 puffer (poisonous), 3 mimic (wears the puffer's
// colours, harmless), 4 pike, 5 crab.
// Body and tail are each painted once on a small canvas (again only when the
// colours change) and then just moved, scaled and turned.
Item {
  id: f
  property int kind: 1
  property real len: 30
  property real dir: 1
  property real wag: 0        // tail phase
  property real pale: 0       // 1 = sick
  property real tilt: 0       // nose up/down, degrees
  property bool dead: false
  property string hero: ""    // a player's colour; empty for the rest

  property string tint: ""    // a player's young wear its colour
  property bool full: false   // a player's, full grown: its marker turns gold
  property string pip: ""     // a dot above it, for a player nearby

  // body height as a share of length
  readonly property real deep: [0.30, 0.42, 0.74, 0.40, 0.19, 0.5][kind]
  readonly property string tone: pale > 0.5 ? "#9fae9f"
    : (hero !== "" ? hero : tint !== "" ? tint : ["#aebfd2", "#4f86b8", "#eaa43a", "#eda33c", "#5f8a58", "#b6553d"][kind])

  width: 1
  height: 1
  transform: [
    Rotation { angle: f.tilt + (f.dead ? 180 : 0) },
    Scale { xScale: f.dir * f.len / 64; yScale: f.len / 64 }
  ]

  onToneChanged: { body.requestPaint(); tail.requestPaint() }
  onDeadChanged: body.requestPaint()
  onKindChanged: { body.requestPaint(); tail.requestPaint() }

  // Drawn for a fish 64 long, nose at x = +32; at twice that size so it stays
  // sharp when the fish is big.
  Canvas {
    id: tail
    visible: f.kind !== 5
    width: 56
    height: 96
    scale: 0.5
    x: -32 - width + 8
    y: -height / 2
    transformOrigin: Item.Right
    rotation: Math.sin(f.wag) * (f.kind === 2 ? 10 : 20)
    onPaint: {
      var ctx = getContext("2d"), w = width, h = height, c = h / 2
      ctx.clearRect(0, 0, w, h)
      var sp = Math.min(c - 2, 64 * f.deep * (f.kind === 4 ? 2.0 : f.kind === 2 ? 0.55 : 1.15))
      ctx.beginPath()
      ctx.moveTo(w, c - 5)
      ctx.quadraticCurveTo(w * 0.55, c - sp * 0.5, w * 0.1, c - sp)
      ctx.quadraticCurveTo(w * 0.42, c, w * 0.1, c + sp)
      ctx.quadraticCurveTo(w * 0.55, c + sp * 0.5, w, c + 5)
      ctx.closePath()
      ctx.fillStyle = Qt.darker(f.tone, 1.35)
      ctx.fill()
      ctx.strokeStyle = Qt.rgba(0, 0, 0, 0.25)
      ctx.lineWidth = 1.5
      for (var k = -2; k <= 2; k++) {
        ctx.beginPath(); ctx.moveTo(w * 0.9, c + k * 2); ctx.lineTo(w * 0.3, c + k * sp * 0.36); ctx.stroke()
      }
    }
  }

  Canvas {
    id: body
    width: 176
    height: 128
    scale: 0.5
    transformOrigin: Item.TopLeft
    x: -44
    y: -32
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      ctx.save()
      ctx.scale(2, 2)
      ctx.translate(44, 32)          // now (0, 0) is the fish's centre, nose at +32
      var tone = f.tone, h = 64 * f.deep, k
      var dark = Qt.darker(tone, 1.7), light = Qt.lighter(tone, 1.5)
      ctx.lineJoin = "round"
      if (f.kind === 5) {
        // crab: legs, claws, shell, eyes on stalks
        ctx.strokeStyle = "#8f3f2e"; ctx.lineWidth = 3.2; ctx.lineCap = "round"
        for (k = 0; k < 3; k++) {
          var ly = -2 + k * 6
          ctx.beginPath(); ctx.moveTo(-18, ly); ctx.lineTo(-30, ly + 3); ctx.lineTo(-34, ly + 12); ctx.stroke()
          ctx.beginPath(); ctx.moveTo(18, ly); ctx.lineTo(30, ly + 3); ctx.lineTo(34, ly + 12); ctx.stroke()
        }
        ctx.fillStyle = "#c9634a"
        for (k = -1; k <= 1; k += 2) {
          ctx.beginPath(); ctx.moveTo(k * 20, -6); ctx.lineTo(k * 30, -16); ctx.stroke()
          ctx.beginPath(); ctx.arc(k * 32, -20, 7, 0, 6.2832); ctx.fill()
          ctx.fillStyle = "#16202a"
          ctx.beginPath(); ctx.moveTo(k * 32, -20); ctx.lineTo(k * 36, -29); ctx.lineTo(k * 29, -27); ctx.closePath(); ctx.fill()
          ctx.fillStyle = "#c9634a"
        }
        var cg = ctx.createLinearGradient(0, -14, 0, 14)
        cg.addColorStop(0, "#d87458"); cg.addColorStop(1, "#7c3324")
        ctx.fillStyle = cg
        ctx.beginPath()
        ctx.moveTo(-24, 2); ctx.bezierCurveTo(-24, -18, 24, -18, 24, 2); ctx.bezierCurveTo(22, 15, -22, 15, -24, 2)
        ctx.fill()
        ctx.strokeStyle = "#8f3f2e"; ctx.lineWidth = 2
        for (k = -1; k <= 1; k += 2) {
          ctx.beginPath(); ctx.moveTo(k * 7, -12); ctx.lineTo(k * 8, -20); ctx.stroke()
          ctx.fillStyle = "#11161c"
          ctx.beginPath(); ctx.arc(k * 8, -21, 2.6, 0, 6.2832); ctx.fill()
        }
        ctx.restore()
        return
      }
      // fins behind the body
      ctx.fillStyle = f.hero !== "" ? "#f2d25a" : Qt.darker(tone, 1.25)
      if (f.kind !== 2) {
        var fh = h * (f.hero !== "" ? 0.75 : 0.45)
        ctx.beginPath()
        ctx.moveTo(8, -h * 0.42); ctx.quadraticCurveTo(-2, -h * 0.5 - fh, -16, -h * 0.5 - fh * 0.7)
        ctx.lineTo(-14, -h * 0.38); ctx.closePath(); ctx.fill()
      }
      ctx.fillStyle = Qt.darker(tone, 1.25)
      ctx.beginPath(); ctx.moveTo(-4, h * 0.4); ctx.lineTo(-16, h * 0.5 + h * 0.3); ctx.lineTo(-14, h * 0.36); ctx.closePath(); ctx.fill()
      // body: dark back, pale belly
      var g = ctx.createLinearGradient(0, -h / 2, 0, h / 2)
      g.addColorStop(0, dark); g.addColorStop(0.4, tone); g.addColorStop(1, light)
      ctx.fillStyle = g
      ctx.beginPath()
      if (f.kind === 2) {
        ctx.moveTo(30, 0); ctx.bezierCurveTo(26, -h * 0.72, -22, -h * 0.72, -27, -3)
        ctx.lineTo(-27, 3); ctx.bezierCurveTo(-22, h * 0.72, 26, h * 0.72, 30, 0)
      } else if (f.kind === 4) {
        ctx.moveTo(34, 1); ctx.bezierCurveTo(18, -h * 0.75, -16, -h * 0.6, -27, -2)
        ctx.lineTo(-27, 2); ctx.bezierCurveTo(-16, h * 0.6, 14, h * 0.7, 34, 1)
      } else {
        ctx.moveTo(32, 0); ctx.bezierCurveTo(22, -h * 0.66, -12, -h * 0.62, -27, -h * 0.1)
        ctx.lineTo(-27, h * 0.1); ctx.bezierCurveTo(-12, h * 0.62, 22, h * 0.66, 32, 0)
      }
      ctx.closePath()
      ctx.fill()
      ctx.save()
      ctx.clip()
      if (f.kind === 0) {
        ctx.fillStyle = "rgba(40,60,90,0.45)"; ctx.fillRect(-28, -2.5, 54, 3.5)
      } else if (f.kind === 2) {
        ctx.fillStyle = "#3a2a18"
        var spots = [[-14, -10, 4], [0, -15, 4.5], [12, -8, 3.5], [-6, 2, 4], [8, 6, 3], [-16, 10, 3]]
        for (k = 0; k < spots.length; k++) { ctx.beginPath(); ctx.arc(spots[k][0], spots[k][1], spots[k][2], 0, 6.2832); ctx.fill() }
      } else if (f.kind === 3) {
        ctx.fillStyle = "#3a2a18"
        ctx.fillRect(-12, -h, 6, h * 2); ctx.fillRect(4, -h, 5, h * 2)
      } else if (f.kind === 4) {
        ctx.fillStyle = "rgba(210,225,170,0.5)"
        for (k = 0; k < 7; k++) { ctx.beginPath(); ctx.arc(-22 + k * 7, (k % 2 ? -1.5 : 1.5), 1.6, 0, 6.2832); ctx.fill() }
      } else if (f.hero === "") {
        ctx.fillStyle = "rgba(20,40,70,0.3)"
        for (k = 0; k < 4; k++) ctx.fillRect(-16 + k * 9, -h, 3, h * 1.1)
      }
      ctx.restore()
      // gill, side fin
      ctx.strokeStyle = "rgba(0,0,0,0.28)"; ctx.lineWidth = 1.2
      ctx.beginPath(); ctx.arc(10, 0, h * 0.34, -1.0, 1.0); ctx.stroke()
      ctx.fillStyle = Qt.darker(tone, 1.4)
      ctx.beginPath(); ctx.moveTo(6, h * 0.1); ctx.quadraticCurveTo(-4, h * 0.32, -8, h * 0.12); ctx.closePath(); ctx.fill()
      // eye
      var er = Math.max(2.2, Math.min(5, h * 0.2)), ex = f.kind === 4 ? 22 : 20, ey = -h * 0.12
      ctx.fillStyle = "#f4f6f2"
      ctx.beginPath(); ctx.arc(ex, ey, er, 0, 6.2832); ctx.fill()
      if (f.dead) {
        ctx.strokeStyle = "#39424c"; ctx.lineWidth = 1.3
        ctx.beginPath(); ctx.moveTo(ex - er * 0.6, ey - er * 0.6); ctx.lineTo(ex + er * 0.6, ey + er * 0.6)
        ctx.moveTo(ex + er * 0.6, ey - er * 0.6); ctx.lineTo(ex - er * 0.6, ey + er * 0.6); ctx.stroke()
      } else {
        ctx.fillStyle = "#11161c"
        ctx.beginPath(); ctx.arc(ex + er * 0.25, ey, er * 0.58, 0, 6.2832); ctx.fill()
      }
      ctx.restore()
    }
  }

  // a player's marker, above it whichever way it faces
  Rectangle {
    visible: f.hero !== "" && !f.dead
    width: f.full ? 14 : 9
    height: width
    rotation: 45
    antialiasing: true
    color: f.full ? "#ffd24a" : f.hero !== "" ? f.hero : "white"
    border.width: 1.5
    border.color: "#f4f6f2"
    x: -width / 2
    y: -64 * f.deep / 2 - 30
  }

  Rectangle {
    visible: f.pip !== "" && !f.dead
    width: 7 * 64 / f.len
    height: width
    radius: width / 2
    color: f.pip !== "" ? f.pip : "white"
    border.width: width * 0.14
    border.color: "#e0101820"
    antialiasing: true
    x: -width / 2
    y: -64 * f.deep / 2 - width * 1.9
  }
}
