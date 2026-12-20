.pragma library

// Windows grouped by workspace, from raw `hyprctl clients -j` objects
// (tested by windowGroups.test.mjs). Used by services/Windows.qml, which
// feeds both the switcher and the Control Pane's Window list.

// Bounding box of a workspace's windows, in compositor pixels — stands in
// for the monitor's usable area without needing monitor geometry.
// ponytail: right for tiled workspaces, whose windows span the usable area;
// a floating layout with lots of empty space around it previews mis-scaled.
// null when there are no windows.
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

// [{ wsId, windows, bounds }], ascending workspace id. Windows of the shell
// itself and pinned ones are left out; workspace 0 collects windows with no
// workspace. Within a group, windows are in reading order of their tiled
// position — top-to-bottom, then left-to-right — not focus history.
// ponytail: rows cluster within a 20px band; a flat two-key sort, not real
// layout awareness, good enough for tiling grids.
function groupByWorkspace(clients) {
    const byWs = {}
    for (const c of clients || []) {
        if (!c || c.class === "org.quickshell" || c.pinned)
            continue
        const ws = (c.workspace && typeof c.workspace.id === "number") ? c.workspace.id : 0
        if (!byWs[ws])
            byWs[ws] = []
        byWs[ws].push(c)
    }
    const wsIds = Object.keys(byWs).map(Number).sort((a, b) => a - b)
    return wsIds.map(ws => {
        const windows = byWs[ws].slice().sort((a, b) => {
            const ay = a.at ? a.at[1] : 0
            const by = b.at ? b.at[1] : 0
            if (Math.abs(ay - by) > 20)
                return ay - by
            const ax = a.at ? a.at[0] : 0
            const bx = b.at ? b.at[0] : 0
            return ax - bx
        })
        return { wsId: ws, windows: windows, bounds: workspaceBounds(windows) }
    })
}

// Every group's window addresses, in group order: what SUPER+Tab walks.
function cycleOrder(groups) {
    const out = []
    for (const g of groups)
        for (const c of g.windows)
            out.push(c.address)
    return out
}
