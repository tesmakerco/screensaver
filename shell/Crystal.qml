import QtQuick

// A snowflake worth eating: six feathered arms, drawn once, with a dark edge so
// it still shows when it lies on snow.
Item {
  id: flake
  property int cut: 0        // which of three patterns
  property real glint: 0     // 0..1, a sparkle passing
  width: 1
  height: 1
  visible: false
  Rectangle { x: -21; y: -21; width: 42; height: 42; radius: 21; color: "#8fd0ff"; opacity: 0.10 + 0.16 * flake.glint }
  Canvas {
    x: -20; y: -20; width: 40; height: 40
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, 40, 40)
      ctx.lineCap = "round"
      var twigs = [[[0.42, 0.34], [0.7, 0.26]], [[0.55, 0.42], [0.8, 0.18]], [[0.34, 0.22], [0.56, 0.32], [0.78, 0.2]]][flake.cut % 3]
      for (var pass = 0; pass < 2; pass++) {
        ctx.strokeStyle = pass ? "#eefaff" : "#1f5f9a"
        ctx.lineWidth = pass ? 1.7 : 4.2
        ctx.beginPath()
        for (var k = 0; k < 6; k++) {
          var a = k * Math.PI / 3 - Math.PI / 2, R = 16, c = Math.cos(a), s = Math.sin(a)
          ctx.moveTo(20, 20); ctx.lineTo(20 + c * R, 20 + s * R)
          for (var t = 0; t < twigs.length; t++) for (var d = -1; d <= 1; d += 2) {
            var q = twigs[t][0] * R, l = twigs[t][1] * R, b = a + d * Math.PI / 3
            ctx.moveTo(20 + c * q, 20 + s * q); ctx.lineTo(20 + c * q + Math.cos(b) * l, 20 + s * q + Math.sin(b) * l)
          }
        }
        ctx.stroke()
      }
      ctx.fillStyle = "#bfe6ff"
      ctx.beginPath(); ctx.arc(20, 20, 2.6, 0, 6.2832); ctx.fill()
    }
  }
}
