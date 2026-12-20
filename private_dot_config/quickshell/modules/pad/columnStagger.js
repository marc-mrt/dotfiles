.pragma library

// Open/close timing and screen-local flight geometry for the pad's window
// copies (tested by columnStagger.test.mjs). Pure logic, no QML types.
//
// r7 (Marc): two sequential phases each way. Open: once the copies cover
// the real windows they fly into the list (SLIDE_MS, entries fading in
// with them), then the grid, clock and tray fade in (FADE_MS). Close runs
// it backwards: grid out, then the flights back, then the real windows
// return. Pad.qml keeps the window mapped for HOLD_MS so unmap cuts off
// neither phase.

var SLIDE_MS = 150
var FADE_MS = 100
// Close: grid fade, then the return flight; the windows are restored here.
var EXIT_SPAN_MS = FADE_MS + SLIDE_MS
// Restore dispatch, the copies' drain (80 ms) and slack before unmap.
var HOLD_MS = EXIT_SPAN_MS + 120

// hyprctl client at/size and monitor x/y already use logical layout units.
// Only the monitor origin changes when mapping into the pad's screen-local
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

// ── Workspace list (r4 W1) ─────────────────────────────────────────────

// Bounding box of a workspace's windows, in compositor pixels — the union
// of their rects, the switcher's windowBounds idea
// (modules/WindowSwitcher.qml): a tiled workspace's windows span the
// usable area, so the box stands in for it. null when there are none.
function workspaceBounds(windows) {
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
    for (const c of windows) {
        const at = c.at || [0, 0]
        const sz = c.size || [0, 0]
        minX = Math.min(minX, at[0])
        minY = Math.min(minY, at[1])
        maxX = Math.max(maxX, at[0] + sz[0])
        maxY = Math.max(maxY, at[1] + sz[1])
    }
    if (!isFinite(minX))
        return null
    return { minX: minX, minY: minY, w: Math.max(1, maxX - minX), h: Math.max(1, maxY - minY) }
}

// Geometry plan for the pad's vertical workspace list: one entry card per
// workspace (the focused one always present, so the accent never
// disappears), each holding that workspace's windows drawn to scale at
// their real tiled positions — the switcher's canvas, scaled down. Every
// coordinate the QML delegates render is computed here so QML stays
// declarative; the copies' stagger delays stay with the flight functions
// above. `groups` comes from SwitcherState._buildGroups (ascending wsId,
// reading-order windows), `monitor` is the pad's monitor, `o` carries the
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
        const bounds = workspaceBounds(g.windows)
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
