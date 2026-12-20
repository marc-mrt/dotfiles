.pragma library

// Pure helpers for live readings: CPU history samples and network rates (tested by readings.test.mjs).

// Rolling sample buffer: oldest first, newest last, at most `cap` long.
// Returns a new array, so a QML property holding it notifies on change.
function pushSample(buf, v, cap) {
    const next = buf.concat([v])
    return next.length > cap ? next.slice(next.length - cap) : next
}

// Bytes per second as a short string (1024-based).
function formatRate(bps) {
    if (bps < 1024) return Math.round(bps) + " B/s"
    if (bps < 1024 * 1024) return (bps / 1024).toFixed(1) + " KB/s"
    return (bps / 1024 / 1024).toFixed(1) + " MB/s"
}
