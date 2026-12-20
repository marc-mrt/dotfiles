.pragma library

// Screen-local flight geometry for the Control Pane's window copies (tested
// by windowList.test.mjs). Pure logic, no QML types; phase timing lives
// in Lifecycle.qml.

// hyprctl client at/size and monitor x/y already use logical layout units.
// Only the monitor origin changes when mapping into the Control Pane's screen-local
// coordinates; applying monitor.scale again would misplace DP-1 copies.
function mapClientRect(client, monitor) {
    const at = client.at || [0, 0]
    const size = client.size || [0, 0]
    return {
        x: at[0] - monitor.x,
        y: at[1] - monitor.y,
        width: size[0],
        height: size[1]
    }
}

// QML animates eased progress; this converts it to the copy's current rect.
function interpolateRect(from, to, progress) {
    return {
        x: from.x + (to.x - from.x) * progress,
        y: from.y + (to.y - from.y) * progress,
        width: from.width + (to.width - from.width) * progress,
        height: from.height + (to.height - from.height) * progress
    }
}

// ── Workspace list ─────────────────────────────────────────────

// Geometry plan for the Control Pane's vertical workspace list: one entry card per
// workspace (the focused one always present, so the accent never
// disappears), each holding that workspace's windows drawn to scale at
// their real tiled positions — the switcher's canvas, scaled down. Every
// coordinate the QML delegates render is computed here so QML stays
// declarative. `groups` comes from Windows.groups (ascending wsId,
// reading-order windows, precomputed bounds), `monitor` is the Control Pane's monitor, `o` carries the
// Metrics tokens: x, entryWidth, cardPad, captionGap, captionH,
// canvasMaxH, entryGap, containerH, tileGap.
function planList(groups, focusedWsId, monitor, o) {
    const entries = []
    const copies = []
    // Workspace 0 is the switcher's bucket for windows it cannot place;
    // the old current-workspace-only column never showed it either.
    const list = groups.filter(g => g.wsId > 0)
    if (focusedWsId > 0 && !list.some(g => g.wsId === focusedWsId))
        list.push({ wsId: focusedWsId, windows: [] })
    list.sort((a, b) => a.wsId - b.wsId)

    const innerW = o.entryWidth - 2 * o.cardPad
    const laid = list.map(g => {
        const bounds = g.bounds
        // An empty workspace still gets a full-box canvas so the entry
        // reads as a card, not a caption stub.
        if (!bounds)
            return { group: g, canvasW: innerW, canvasH: o.canvasMaxH, minX: 0, minY: 0 }
        const scale = Math.min(innerW / bounds.w, o.canvasMaxH / bounds.h)
        return { group: g, canvasW: bounds.w * scale, canvasH: bounds.h * scale,
            scale: scale, minX: bounds.minX, minY: bounds.minY }
    })

    const entryH = e => o.cardPad + e.canvasH + o.captionGap + o.captionH + o.cardPad
    const totalH = laid.reduce((sum, e) => sum + entryH(e), 0)
        + Math.max(0, laid.length - 1) * o.entryGap
    let y = (o.containerH - totalH) / 2

    for (const e of laid) {
        const canvasX = o.x + o.cardPad + (innerW - e.canvasW) / 2
        const canvasY = y + o.cardPad
        entries.push({
            wsId: e.group.wsId,
            active: e.group.wsId === focusedWsId,
            x: o.x,
            y: y,
            width: o.entryWidth,
            height: entryH(e),
            canvasX: canvasX,
            canvasY: canvasY,
            canvasW: e.canvasW,
            canvasH: e.canvasH
        })
        for (const w of e.group.windows) {
            const at = w.at || [0, 0]
            const sz = w.size || [0, 0]
            // Same inset and minimum as the switcher's tiles: tileGap on
            // every side gives adjacent copies breathing room.
            const slot = {
                x: canvasX + (at[0] - e.minX) * e.scale + o.tileGap / 2,
                y: canvasY + (at[1] - e.minY) * e.scale + o.tileGap / 2,
                width: Math.max(8, sz[0] * e.scale - o.tileGap),
                height: Math.max(8, sz[1] * e.scale - o.tileGap)
            }
            // Only the focused workspace's windows are on screen; the others'
            // copies start and end in their slot.
            const flies = e.group.wsId === focusedWsId
            copies.push({
                client: w,
                flies: flies,
                sourceRect: flies ? mapClientRect(w, monitor) : slot,
                slot: slot
            })
        }
        y += entryH(e) + o.entryGap
    }
    return { entries: entries, copies: copies }
}
