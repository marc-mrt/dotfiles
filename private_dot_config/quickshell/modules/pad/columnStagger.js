.pragma library

// Stagger timing for the pad's window-column slots (r2 U4, tested by
// columnStagger.test.mjs). Pure logic: index/count in, milliseconds out.
//
// Entry cascades top-to-bottom (slot 0 starts the moment the client list
// lands). The cascade is capped so a busy workspace never leaves slots
// still flying in half a second after the pad opened.
//
// Exit runs reversed (bottom slot leaves first) and carries a hard
// deadline: Pad.qml keeps the pad window mapped for HOLD_MS after
// shown=false, so the whole cascade plus one slide must fit inside that,
// with a safety margin — otherwise the last slots get cut off mid-flight
// by the unmap.

// Matched the column's existing slide: 260 ms OutCubic.
var SLIDE_MS = 260
// How long one slot's exit slide lasts (same easing as the slide).
var EXIT_SLIDE_MS = SLIDE_MS
// The close hold in Pad.qml that keeps the window mapped for the exit.
var HOLD_MS = 340
// Slack between the last slot landing and the unmap.
var MARGIN_MS = 20
// Entry: delay added per slot index, capped at ENTRY_MAX_MS total skew.
var ENTRY_STEP_MS = 40
var ENTRY_MAX_MS = 240
// Exit: nominal per-slot step, squeezed if the count would overrun the hold.
var EXIT_STEP_MS = 30

// Delay before slot `index` starts its slide-in.
function entryDelay(index) {
    return Math.min(index * ENTRY_STEP_MS, ENTRY_MAX_MS)
}

// Delay before slot `index` (of `count`) starts its slide-out. The bottom
// slot (index count-1) leaves first, slot 0 last.
function exitDelay(index, count) {
    if (count <= 1)
        return 0
    const budget = HOLD_MS - EXIT_SLIDE_MS - MARGIN_MS
    const step = Math.min(EXIT_STEP_MS, budget / (count - 1))
    return Math.round((count - 1 - index) * step)
}

// Total time from close request until every slot has finished leaving.
function exitTotal(count) {
    return EXIT_SLIDE_MS + exitDelay(0, count)
}
