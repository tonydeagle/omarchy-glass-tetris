import QtQuick
import "TetrisEngine.js" as Engine

Canvas {
  id: canvas

  property string pieceType: ""
  property var pieceColors: ({})
  property int cellSize: 10
  property bool dimmed: false

  onPieceTypeChanged: requestPaint()
  onPieceColorsChanged: requestPaint()
  onDimmedChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.clearRect(0, 0, width, height)
    if (!pieceType) return

    var info = Engine.previewCells(pieceType)
    if (!info || info.cells.length === 0) return

    var baseHex = (pieceColors && pieceColors[pieceType]) ? pieceColors[pieceType] : "#38e8ff"
    var cs = cellSize
    var gap = 1.5
    var totalW = info.cols * cs
    var totalH = info.rows * cs
    var ox = Math.floor((width - totalW) / 2)
    var oy = Math.floor((height - totalH) / 2)

    ctx.save()
    ctx.globalAlpha = dimmed ? 0.38 : 0.96

    for (var i = 0; i < info.cells.length; i++) {
      var bx = ox + info.cells[i][0] * cs + gap * 0.5
      var by = oy + info.cells[i][1] * cs + gap * 0.5
      var bw = cs - gap
      var bh = cs - gap
      var r = Math.max(2, bw * 0.24)

      // Rounded crystal cell
      ctx.beginPath()
      ctx.roundedRect(bx, by, bw, bh, r, r)
      var grad = ctx.createLinearGradient(bx, by, bx + bw, by + bh)
      grad.addColorStop(0.0, Qt.lighter(baseHex, 1.24).toString())
      grad.addColorStop(0.55, baseHex)
      grad.addColorStop(1.0, Qt.darker(baseHex, 1.32).toString())
      ctx.fillStyle = grad
      ctx.fill()

      // Top glass specular highlight
      ctx.beginPath()
      ctx.roundedRect(bx + 1, by + 1, bw - 2, Math.max(2, bh * 0.36), r * 0.65, r * 0.65)
      ctx.fillStyle = "rgba(255, 255, 255, 0.34)"
      ctx.fill()

      // Crisp crystal rim
      ctx.beginPath()
      ctx.roundedRect(bx + 0.5, by + 0.5, bw - 1, bh - 1, r, r)
      ctx.strokeStyle = "rgba(255, 255, 255, 0.38)"
      ctx.lineWidth = 0.8
      ctx.stroke()
    }

    ctx.restore()
  }
}
