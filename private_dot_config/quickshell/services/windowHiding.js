.pragma library

// Pure half of services/WindowHiding.qml (tested by windowHiding.test.mjs):
// which windows to hide, the hyprctl batch that snapshots their alpha, and
// the hide queue that keeps one snapshot in flight and drops stale ones.

// Hyprland keeps active, inactive and fullscreen alpha as separate props.
var PROPS = ["opacity", "opacity_inactive", "opacity_fullscreen"]
function validAddress(client) {
    return client && typeof client.address === "string"
        && /^0x[0-9a-f]+$/i.test(client.address)
}

// Every window on the Control Pane's monitor: other workspaces are hidden too, so
// switching workspace while the Control Pane is open never slides a real window in.
function monitorAddresses(clients, monitorId) {
    const out = []
    for (const client of clients || []) {
        if (!validAddress(client) || client.class === "org.quickshell" || client.pinned)
            continue
        if (client.monitor === monitorId)
            out.push(client.address)
    }
    return out
}

function allAddresses(clients) {
    const out = []
    for (const client of clients || []) {
        if (validAddress(client) && client.class !== "org.quickshell")
            out.push(client.address)
    }
    return out
}

function snapshotBatch(addresses) {
    const commands = []
    for (const address of addresses || []) {
        for (const prop of PROPS)
            commands.push("getprop address:" + address + " " + prop)
    }
    return commands.join(";")
}

function parseSnapshots(text) {
    const out = []
    for (const line of String(text || "").split("\n")) {
        const trimmed = line.trim()
        if (!trimmed)
            continue
        try {
            out.push(JSON.parse(trimmed))
        } catch (e) {
            // A vanished client can interleave an error with the batch output.
        }
    }
    return out
}

function mergeHidden(current, addresses, values) {
    const out = (current || []).slice()
    for (let i = 0; i < (addresses || []).length; ++i) {
        const address = addresses[i]
        if (out.some(item => item.address === address))
            continue
        out.push({ address: address, values: values[i] })
    }
    return out
}

// Saved alpha per address from a snapshot's rows (PROPS.length per address).
// Missing, non-numeric or zero reads become 1: zero can be a previous
// instance's interrupted hide, and restoring it would leave the window gone.
function savedValues(rows, count) {
    const out = []
    for (let i = 0; i < count; ++i) {
        const saved = []
        for (let p = 0; p < PROPS.length; ++p) {
            const row = rows[i * PROPS.length + p]
            const value = row ? Number(row[PROPS[p]]) : 1
            saved.push(isFinite(value) && value > 0 ? Math.min(1, value) : 1)
        }
        out.push(saved)
    }
    return out
}

// ── Hide queue ─────────────────────────────────────────────────────────
// One `hyprctl --batch` snapshot runs at a time; while it runs, the latest
// request waits and earlier ones are dropped. A cancel (the Control Pane
// closing) bumps the epoch, so a snapshot already in flight lands as a no-op
// instead of hiding windows that are on their way back. Nothing starts before
// the startup sweep has run (`ready`).
//
// Every step returns { queue, start, apply }: `start` is the address list to
// snapshot now (or null), `apply` the addresses whose finished snapshot should
// be applied (or null).

function emptyQueue() {
    return { epoch: 0, ready: false, pending: null, inFlight: null }
}

function advance(queue, apply) {
    const q = Object.assign({}, queue)
    let start = null
    if (q.ready && !q.inFlight && q.pending) {
        q.inFlight = q.pending
        q.pending = null
        start = q.inFlight.addresses
    }
    return { queue: q, start: start, apply: apply || null }
}

function requestHide(queue, addresses) {
    const epoch = queue.epoch + 1
    const pending = addresses && addresses.length > 0
        ? { epoch: epoch, addresses: addresses } : null
    return advance(Object.assign({}, queue, { epoch: epoch, pending: pending }))
}

function cancelHide(queue) {
    return advance(Object.assign({}, queue, { epoch: queue.epoch + 1, pending: null }))
}

function markReady(queue) {
    return advance(Object.assign({}, queue, { ready: true }))
}

function snapshotFinished(queue) {
    const done = queue.inFlight
    const apply = done && done.epoch === queue.epoch ? done.addresses : null
    return advance(Object.assign({}, queue, { inFlight: null }), apply)
}
