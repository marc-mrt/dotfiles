import QtQuick
import "../../config"

// Soft CPU history for the System big card: area + line over the lower part,
// starting right of the label block, clipped to the card's rounded corners
// and faded in from the left so it never touches the label or state line.
// Display-only (sits under the card's MouseArea).
Canvas {
    id: root

    property var history: []
    property real radius: Metrics.tideRadiusTile
    // Left edge of the chart: right of the "System" label / state line.
    property real startX: 180

    x: 0
    y: parent.height * 0.55
    width: parent.width
    height: parent.height * 0.45

    onHistoryChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const n = root.history.length
        if (n < 2)
            return
        const w = width, h = height, x0 = root.startX
        const a = Colors.accent
        const rgba = (al) => "rgba(" + Math.round(a.r * 255) + "," + Math.round(a.g * 255) + "," + Math.round(a.b * 255) + "," + al + ")"
        // Clip to the card's rounded corners (the canvas ends at the card's bottom edge).
        ctx.beginPath()
        ctx.roundedRect(0, -60, w, h + 60, root.radius, root.radius)
        ctx.clip()
        // Fixed 40-sample window: a short history grows in from the right.
        const cap = 40
        const pts = []
        for (let i = 0; i < n; i++) {
            const v = Math.max(0, Math.min(100, root.history[i])) / 100
            pts.push([x0 + (cap - n + i) * (w - x0) / (cap - 1), h * (1 - 0.15 - 0.75 * v)])
        }
        ctx.beginPath()
        ctx.moveTo(pts[0][0], h)
        for (const p of pts) ctx.lineTo(p[0], p[1])
        ctx.lineTo(w, h)
        ctx.closePath()
        const g = ctx.createLinearGradient(0, 0, 0, h)
        g.addColorStop(0, rgba(0))
        g.addColorStop(1, rgba(0.22))
        ctx.fillStyle = g
        ctx.fill()
        ctx.beginPath()
        ctx.moveTo(pts[0][0], pts[0][1])
        for (const p of pts) ctx.lineTo(p[0], p[1])
        ctx.strokeStyle = rgba(0.55)
        ctx.lineWidth = 1.5
        ctx.stroke()
        // Fade in from the left edge.
        ctx.globalCompositeOperation = "destination-out"
        const hg = ctx.createLinearGradient(x0, 0, x0 + 90, 0)
        hg.addColorStop(0, "rgba(0,0,0,1)")
        hg.addColorStop(1, "rgba(0,0,0,0)")
        ctx.fillStyle = hg
        ctx.fillRect(x0 - 2, -60, 92, h + 60)
    }
}
