.pragma library

// Window selection for the pad's temporary opacity override. Kept pure so
// the hide set and the accumulated close/startup restore set are testable.
function validAddress(client) {
    return client && typeof client.address === "string"
        && /^0x[0-9a-f]+$/i.test(client.address)
}

// Every window on the pad's monitor: other workspaces are hidden too, so
// switching workspace while the pad is open never slides a real window in.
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

// How the real window looked before the pad took focus, so its copy can
// start (and end) with the same alpha and dim. `saved` is the window's
// [active, inactive, fullscreen] alpha snapshot; an override below 1
// replaces the global inactive alpha.
function restingLook(active, saved, o) {
    if (active)
        return { alpha: saved[0] < 1 ? saved[0] : 1, dim: 0 }
    return {
        alpha: saved[1] < 1 ? saved[1] : o.inactiveOpacity,
        dim: o.dimInactive ? o.dimStrength : 0
    }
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
        commands.push("getprop address:" + address + " opacity")
        commands.push("getprop address:" + address + " opacity_inactive")
        commands.push("getprop address:" + address + " opacity_fullscreen")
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
