.pragma library

// Spatial cursor over arbitrary card rects. Cards sharing a row/column band
// win before diagonal cards. Inside that band the nearest centre in the key's
// direction wins, then the nearest cross-axis centre; at an edge the same
// ordering wraps to the far side, so no arrow ever strands the cursor.
function walk(items, currentId, direction) {
    if (items.length === 0)
        return ""
    let current = null
    for (let i = 0; i < items.length; ++i) {
        if (items[i].id === currentId) {
            current = items[i]
            break
        }
    }
    if (!current)
        return items[0].id
    if (items.length === 1)
        return currentId

    const horizontal = direction === "left" || direction === "right"
    const sign = direction === "left" || direction === "up" ? -1 : 1
    const cx = current.x + current.w / 2
    const cy = current.y + current.h / 2
    const others = []
    const band = []
    for (let i = 0; i < items.length; ++i) {
        const item = items[i]
        if (item.id === currentId)
            continue
        others.push(item)
        const overlaps = horizontal
            ? item.y < current.y + current.h && item.y + item.h > current.y
            : item.x < current.x + current.w && item.x + item.w > current.x
        if (overlaps)
            band.push(item)
    }

    function delta(item) {
        const centre = horizontal ? item.x + item.w / 2 : item.y + item.h / 2
        return (centre - (horizontal ? cx : cy)) * sign
    }
    function cross(item) {
        const centre = horizontal ? item.y + item.h / 2 : item.x + item.w / 2
        return Math.abs(centre - (horizontal ? cy : cx))
    }
    function directional(pool, forward) {
        return pool.filter(item => forward ? delta(item) > 0 : delta(item) < 0)
    }

    const pool = band.length > 0 ? band : others
    let candidates = directional(pool, true)
    let wrapping = false
    if (candidates.length === 0) {
        candidates = directional(pool, false)
        wrapping = true
    }
    if (candidates.length === 0)
        return currentId

    let best = candidates[0]
    for (let i = 1; i < candidates.length; ++i) {
        const item = candidates[i]
        const itemPrimary = Math.abs(delta(item))
        const bestPrimary = Math.abs(delta(best))
        if ((wrapping && itemPrimary > bestPrimary)
                || (!wrapping && itemPrimary < bestPrimary)
                || (itemPrimary === bestPrimary && cross(item) < cross(best)))
            best = item
    }
    return best.id
}
