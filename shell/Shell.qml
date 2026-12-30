import QtQuick

// A shell on the reef, drawn from where it sits. Open and glowing it waits for a
// full-grown player; shut, with the pearl showing, it is that player's for good.
Item {
  id: shell
  property color tone: "#2fb7a6"
  property bool done: false
  property real pulse: 0
  width: 1
  height: 1
  onDoneChanged: art.requestPaint()
  Rectangle { visible: !shell.done; x: -46; y: -64; width: 92; height: 92; radius: 46; color: shell.tone; opacity: 0.12 + 0.12 * shell.pulse }
  Rectangle { visible: !shell.done; x: -28; y: -46; width: 56; height: 56; radius: 28; color: shell.tone; opacity: 0.16 + 0.2 * shell.pulse }
  Canvas {
    id: art
    x: -30; y: -44; width: 60; height: 48
    onPaint: {
      var ctx = getContext("2d"), k
      ctx.clearRect(0, 0, 60, 48)
      ctx.lineJoin = "round"
      function valve(tilt, squash) {
        ctx.save(); ctx.translate(30, 40); ctx.rotate(tilt); ctx.scale(1, squash)
        ctx.beginPath(); ctx.moveTo(-5, 0)
        for (var i = 0; i <= 6; i++) {
          var a = Math.PI + 0.25 + (Math.PI - 0.5) * i / 6, b = a - (Math.PI - 0.5) / 12
          if (i) ctx.quadraticCurveTo(Math.cos(b) * 27, Math.sin(b) * 27, Math.cos(a) * 24, Math.sin(a) * 24)
          else ctx.lineTo(Math.cos(a) * 24, Math.sin(a) * 24)
        }
        ctx.lineTo(5, 0); ctx.closePath()
        ctx.fillStyle = Qt.lighter(shell.tone, 1.25); ctx.fill()
        ctx.strokeStyle = Qt.darker(shell.tone, 1.7); ctx.lineWidth = 1.4; ctx.stroke()
        ctx.beginPath()
        for (i = 1; i < 6; i++) { a = Math.PI + 0.25 + (Math.PI - 0.5) * i / 6; ctx.moveTo(0, 0); ctx.lineTo(Math.cos(a) * 21, Math.sin(a) * 21) }
        ctx.lineWidth = 1; ctx.stroke(); ctx.restore()
      }
      valve(0, shell.done ? 0.85 : 1.25)
      ctx.fillStyle = Qt.darker(shell.tone, 1.5)
      ctx.beginPath(); ctx.ellipse(8, 35, 44, 10); ctx.fill()
      if (shell.done) {
        var g = ctx.createRadialGradient(28, 30, 1, 30, 33, 8)
        g.addColorStop(0, "#ffffff"); g.addColorStop(1, "#d9c9dc")
        ctx.fillStyle = g
        ctx.beginPath(); ctx.arc(30, 33, 7, 0, 6.2832); ctx.fill()
      }
    }
  }
}
