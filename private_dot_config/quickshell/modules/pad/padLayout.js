.pragma library

// Pad grid geometry from the screen size, as plain JS so it is testable with
// node (padLayout.test.mjs). m = the Metrics tokens it needs.
// The stack clock -> cluster -> strip is centred vertically; cluster + rail
// is centred horizontally in the area right of the window column.
function compute(w, h, m) {
    const side = 2 * m.tileSide + m.gap
    const railW = (side - 3 * m.gap) / 4
    const stripW = 8 * m.stripTile + 5 * m.gap   // 5 tiles + a 3-tile slider
    const stackH = m.clockBlockH + m.clockGap + side + m.stripOffset + m.stripTile
    const x = m.contentLeft + (w - m.contentLeft - side - railW - m.gap) / 2
    const clockY = (h - stackH) / 2
    const y = clockY + m.clockBlockH + m.clockGap
    return {
        clock: { x: x, y: clockY, width: side, height: m.clockBlockH },
        cluster: { x: x, y: y, width: side, height: side },
        rail: { x: x + side + m.gap, y: y, width: railW, height: side },
        strip: { x: x + (side - stripW) / 2, y: y + side + m.stripOffset,
            width: stripW, height: m.stripTile },
        panel: { x: x, y: y, width: side + m.gap + railW,
            height: side + m.stripOffset + m.stripTile }
    }
}
