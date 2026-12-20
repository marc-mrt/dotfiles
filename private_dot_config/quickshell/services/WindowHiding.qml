pragma Singleton
import QtQuick
import Quickshell.Io
import Quickshell.Hyprland
import "windowHiding.js" as Hiding

// Hides real windows behind the Control Pane's copies and hands them back
// exactly as they were. Hyprland has no "hide": a window goes to zero alpha
// through set_prop, and its own alpha is snapshotted first so restore puts
// back the user's values (rules, inactive translucency), not a guess. The
// snapshot queue lives in windowHiding.js; this file only runs its commands.
//
// The Control Pane's lifecycle (modules/controlpane/Lifecycle.qml) is the
// only caller: keepActiveLook on open, hide once the copies cover their
// windows, cancel on close, restore once the copies have flown back.
QtObject {
    id: root

    // { address, values } for every hidden window, values in Hiding.PROPS order.
    property var hidden: []
    property var queue: Hiding.emptyQueue()
    // The window focused when the Control Pane opened; see keepActiveLook.
    property string activeLook: ""

    function setAlpha(address, values, override) {
        for (let i = 0; i < Hiding.PROPS.length; ++i)
            Hypr.setWindowProp(address, Hiding.PROPS[i],
                String(values[i]) + (override ? " override" : ""))
    }

    // Keeps the focused window undimmed at its active alpha while the
    // Control Pane holds focus; restore() hands both back.
    function keepActiveLook(address) {
        const bare = Hypr.bareAddress(address)
        if (!/^[0-9a-f]+$/i.test(bare))
            return
        activeLook = "0x" + bare
        Hypr.setWindowProp(activeLook, "no_dim", "1")
        Hypr.setWindowProp(activeLook, "opacity_inactive", "1 override")
    }

    // Every window on `monitorId` goes to zero alpha once its snapshot lands.
    function hide(clients, monitorId) {
        run(Hiding.requestHide(queue, Hiding.monitorAddresses(clients, monitorId)))
    }

    // Drop pending hides; a snapshot in flight lands as a no-op.
    function cancel() {
        run(Hiding.cancelHide(queue))
    }

    function restore() {
        cancel()
        const items = hidden
        hidden = []
        // Restoring must not override: an override would pin the saved
        // multiplier as the window's absolute alpha.
        for (const item of items)
            setAlpha(item.address, item.values, false)
        if (activeLook !== "") {
            if (!items.some(i => i.address === activeLook))
                Hypr.setWindowProp(activeLook, "opacity_inactive", "1")
            Hypr.setWindowProp(activeLook, "no_dim", "unset")
            activeLook = ""
        }
        // Hyprland's fade from 0 and its focus dim transition would play
        // after the copies are gone; keep animations off until they settle.
        animRelease.addresses = animRelease.addresses.concat(items.map(i => i.address))
        animRelease.restart()
    }

    // Snapshots start on the next tick: a finished one is still inside
    // its own Process's handler, which cannot restart it.
    function run(step) {
        queue = step.queue
        if (step.start)
            Qt.callLater(startSnapshot, step.start)
    }

    function startSnapshot(addresses) {
        snapshotProc.command = ["hyprctl", "--batch", "-j", Hiding.snapshotBatch(addresses)]
        snapshotProc.running = true
    }

    function applySnapshot(addresses, text) {
        const values = Hiding.savedValues(Hiding.parseSnapshots(text), addresses.length)
        hidden = Hiding.mergeHidden(hidden, addresses, values)
        for (const address of addresses) {
            // The configured opacity fade is 1s; copies must not fly over a
            // still-visible original. no_anim has a real unset, unlike alpha.
            Hypr.setWindowProp(address, "no_anim", "1")
            setAlpha(address, [0, 0, 0], true)
        }
    }

    property Timer animRelease: Timer {
        property var addresses: []
        interval: 800
        onTriggered: {
            if (root.hidden.length > 0)
                return
            for (const address of addresses)
                Hypr.setWindowProp(address, "no_anim", "unset")
            addresses = []
        }
    }

    property Process snapshotProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const step = Hiding.snapshotFinished(root.queue)
                if (step.apply)
                    root.applySnapshot(step.apply, text)
                root.run(step)
            }
        }
    }

    // A reload drops `hidden`. Clear only zero alpha left by an interrupted
    // Control Pane; normal user/rule opacities must survive every reload.
    property var startupAddresses: []

    property Process startupClients: Process {
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let clients = []
                try {
                    clients = JSON.parse(text)
                } catch (e) {
                    clients = []
                }
                root.startupAddresses = Hiding.allAddresses(clients)
                if (root.startupAddresses.length === 0) {
                    root.run(Hiding.markReady(root.queue))
                    return
                }
                startupSnapshots.command = ["hyprctl", "--batch", "-j",
                    Hiding.snapshotBatch(root.startupAddresses)]
                startupSnapshots.running = true
            }
        }
    }

    property Process startupSnapshots: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = Hiding.parseSnapshots(text)
                const n = Hiding.PROPS.length
                for (let i = 0; i < rows.length; ++i) {
                    const prop = Hiding.PROPS[i % n]
                    const address = root.startupAddresses[Math.floor(i / n)]
                    if (address && Number(rows[i][prop]) === 0) {
                        Hypr.setWindowProp(address, "no_anim", "1")
                        Hypr.setWindowProp(address, prop, "1")
                        Hypr.setWindowProp(address, "no_anim", "unset")
                    }
                }
                root.run(Hiding.markReady(root.queue))
            }
        }
    }

    Component.onCompleted: startupClients.running = true
}
