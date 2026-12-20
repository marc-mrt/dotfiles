.pragma library

// Window selection for the pad's temporary opacity override. Kept pure so
// the hide set and the accumulated close/startup restore set are testable.
function validAddress(client) {
    return client && typeof client.address === "string"
        && /^0x[0-9a-f]+$/i.test(client.address)
}

function workspaceAddresses(clients, workspaceId) {
    const out = []
    for (const client of clients || []) {
        if (!validAddress(client) || client.class === "org.quickshell" || client.pinned)
            continue
        if (client.workspace && client.workspace.id === workspaceId)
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
