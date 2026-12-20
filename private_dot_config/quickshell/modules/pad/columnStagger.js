.pragma library

// Stagger timing and screen-local flight geometry for the pad's window
// copies (tested by columnStagger.test.mjs). Pure logic, no QML types.
//
// Entry holds the first frame on the real window rects, then cascades
// top-to-bottom. The cascade is capped so a busy workspace never leaves
// slots still flying in half a second after the pad opened.
//
// Exit runs reversed (bottom slot leaves first) inside EXIT_SPAN_MS. Only
// after every copy reaches its real rect does the scrim fade; Pad.qml keeps
// the window mapped for HOLD_MS so the unmap cannot cut off either phase.

// Matched the column's existing slide: 260 ms OutCubic.
var SLIDE_MS = 260
// How long one slot's exit slide lasts (same easing as the slide).
var EXIT_SLIDE_MS = SLIDE_MS
// The source pose holds while the scrim covers the originals completely.
var ENTRY_HOLD_MS = 120
var SCRIM_ENTRY_FADE_MS = 100
// Maximum close time from the first return flight to the last copy landing.
var EXIT_SPAN_MS = 320
// The scrim starts fading only after the return-flight span.
var SCRIM_FADE_MS = 140
// Slack between the scrim disappearing and the unmap.
var MARGIN_MS = 20
// The close hold in Pad.qml covers return flight, scrim fade and slack.
var HOLD_MS = EXIT_SPAN_MS + SCRIM_FADE_MS + MARGIN_MS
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
    const budget = EXIT_SPAN_MS - EXIT_SLIDE_MS
    const step = Math.min(EXIT_STEP_MS, budget / (count - 1))
    return Math.round((count - 1 - index) * step)
}

// Total time from close request until every slot has finished leaving.
function exitTotal(count) {
    return EXIT_SLIDE_MS + exitDelay(0, count)
}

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
