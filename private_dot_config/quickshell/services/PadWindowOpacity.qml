pragma Singleton
import QtQuick
import Quickshell.Io
import Quickshell.Hyprland
import "../modules/pad/windowOpacity.js" as WindowOpacity

// Temporary per-window opacity for the pad's live copies. Active, inactive
// and fullscreen alpha are separate setprop values on Hyprland 0.57.2.
QtObject {
    id: root

    property var hidden: []
    property bool restoring: false
    readonly property var props: ["opacity", "opacity_inactive", "opacity_fullscreen"]
    property int epoch: 0
    property var pendingHide: null
    property var activeHide: null
    property bool startupDone: false
    property var startupAddresses: []

    function setOpacity(address, prop, value) {
        Hyprland.dispatch("hl.dsp.window.set_prop({ prop = '" + prop + "', value = '"
            + value + "', window = 'address:" + address + "' })")
    }

    // Hiding overrides Hyprland's global alpha; restoring must not, or the
    // window keeps the saved multiplier as its absolute alpha (inactive
    // windows would stop being translucent after the first pad open).
    function setWindowOpacity(address, values, override) {
        for (let i = 0; i < props.length; ++i)
            setOpacity(address, props[i], String(values[i]) + (override ? " override" : ""))
    }

    // The window focused when the pad opened keeps no_dim and its active
    // alpha while the pad holds focus; restoreNow hands both back.
    property string activeLook: ""

    function keepActiveLook(address) {
        const bare = String(address).replace(/^0x/, "")
        if (!/^[0-9a-f]+$/i.test(bare))
            return
        activeLook = "0x" + bare
        setOpacity(activeLook, "no_dim", "1")
        setOpacity(activeLook, "opacity_inactive", "1 override")
    }

    function hideMonitor(clients, monitorId, callback) {
        restoreTimer.stop()
        restoring = false
        ++epoch
        const addresses = WindowOpacity.monitorAddresses(clients, monitorId)
        if (addresses.length === 0) {
            pendingHide = null
            callback()
            return
        }
        pendingHide = { epoch: epoch, addresses: addresses, callback: callback }
        beginHide()
    }

    function beginHide() {
        if (!startupDone || snapshotProc.running || activeHide || !pendingHide)
            return
        activeHide = pendingHide
        pendingHide = null
        snapshotProc.command = ["hyprctl", "--batch", "-j",
            WindowOpacity.snapshotBatch(activeHide.addresses)]
        snapshotProc.running = true
    }

    function finishSnapshot(text) {
        const active = activeHide
        activeHide = null
        if (active && active.epoch === epoch) {
            const snapshots = WindowOpacity.parseSnapshots(text)
            const values = []
            for (let i = 0; i < active.addresses.length; ++i) {
                const saved = []
                for (let p = 0; p < props.length; ++p) {
                    const row = snapshots[i * props.length + p]
                    const value = row ? Number(row[props[p]]) : 1
                    // Zero here can be a previous instance's interrupted hide.
                    saved.push(isFinite(value) && value > 0 ? Math.min(1, value) : 1)
                }
                values.push(saved)
            }
            hidden = WindowOpacity.mergeHidden(hidden, active.addresses, values)
            for (const address of active.addresses) {
                // The configured opacity fade is 1s; copies must not fly over a
                // still-visible original. no_anim has a real unset, unlike alpha.
                setOpacity(address, "no_anim", "1")
                setWindowOpacity(address, [0, 0, 0], true)
            }
            active.callback()
        }
        Qt.callLater(beginHide)
    }

    function restoreAfter(delay) {
        ++epoch
        pendingHide = null
        activeHide = null
        restoring = true
        restoreTimer.interval = delay
        restoreTimer.restart()
    }

    function restoreNow() {
        restoreTimer.stop()
        const addresses = hidden
        hidden = []
        restoring = false
        for (const item of addresses)
            setWindowOpacity(item.address, item.values, false)
        if (activeLook !== "") {
            if (!addresses.some(i => i.address === activeLook))
                setOpacity(activeLook, "opacity_inactive", "1")
            setOpacity(activeLook, "no_dim", "unset")
            activeLook = ""
        }
        // Hyprland's fade from 0 and its focus dim transition would play
        // after the copies are gone; keep animations off until they settle.
        animRelease.addresses = animRelease.addresses.concat(addresses.map(i => i.address))
        animRelease.restart()
    }

    property Timer animRelease: Timer {
        property var addresses: []
        interval: 800
        onTriggered: {
            if (root.hidden.length > 0)
                return
            for (const address of addresses)
                root.setOpacity(address, "no_anim", "unset")
            addresses = []
        }
    }

    property Timer restoreTimer: Timer {
        onTriggered: root.restoreNow()
    }

    property Process snapshotProc: Process {
        stdout: StdioCollector {
            onStreamFinished: root.finishSnapshot(text)
        }
        onExited: Qt.callLater(root.beginHide)
    }

    // A reload drops `hidden`. Clear only zero alpha fields left by an
    // interrupted pad; normal user/rule opacities must survive every reload.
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
                const addresses = WindowOpacity.allAddresses(clients)
                root.startupAddresses = addresses
                if (addresses.length === 0) {
                    root.startupDone = true
                    root.beginHide()
                    return
                }
                startupSnapshots.command = ["hyprctl", "--batch", "-j",
                    WindowOpacity.snapshotBatch(addresses)]
                startupSnapshots.running = true
            }
        }
    }

    property Process startupSnapshots: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = WindowOpacity.parseSnapshots(text)
                for (let i = 0; i < rows.length; ++i) {
                    const row = rows[i]
                    const prop = root.props[i % root.props.length]
                    const address = root.startupAddresses[Math.floor(i / root.props.length)]
                    if (address && Number(row[prop]) === 0) {
                        root.setOpacity(address, "no_anim", "1")
                        root.setOpacity(address, prop, "1")
                        root.setOpacity(address, "no_anim", "unset")
                    }
                }
                root.startupDone = true
                root.beginHide()
            }
        }
    }

    Component.onCompleted: startupClients.running = true
}
