.pragma library

// Pad grid geometry from the screen size, as plain JS so it is testable with
// node (padLayout.test.mjs). m = the Metrics tokens it needs.
// The stack clock -> cluster -> strip is centred vertically; the whole
// composition (cluster + rail, the Power/Reboot column included) is centred
// horizontally on the screen itself — r3 (Marc). The window column is a
// transient overlay (slides in and out, empty on an empty workspace), so it
// is not part of the visual group being centred.
function compute(w, h, m) {
    const side = 2 * m.tileSide + m.gap
    const railW = (side - 3 * m.gap) / 4
    const stripW = 7 * m.stripTile + 6 * m.gap   // 7 square tiles
    const compW = side + m.gap + railW
    const stackH = m.clockBlockH + m.clockGap + side + m.stripOffset + m.stripTile
    const x = (w - compW) / 2
    // Clock/date/dots and strip hang off the same centre as cluster + rail
    // (r3: "consider all widgets to align"), i.e. the screen centre.
    const mid = x + compW / 2
    const clockY = (h - stackH) / 2
    const y = clockY + m.clockBlockH + m.clockGap
    return {
        clock: { x: mid - side / 2, y: clockY, width: side, height: m.clockBlockH },
        cluster: { x: x, y: y, width: side, height: side },
        rail: { x: x + side + m.gap, y: y, width: railW, height: side },
        strip: { x: mid - stripW / 2, y: y + side + m.stripOffset,
            width: stripW, height: m.stripTile },
        panel: { x: x, y: y, width: compW,
            height: side + m.stripOffset + m.stripTile }
    }
}
