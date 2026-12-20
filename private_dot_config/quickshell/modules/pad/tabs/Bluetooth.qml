import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../services"
import ".." // TideRow lives beside the other panel bodies
import "../../ui" as W

// Panel body behind the Bluetooth tile, drawn in SoundPanel's row language
// (TideRow).
//
// Two pages (W.PageBar, shown while powered): "Devices" is glanceable
// status — known devices, tap to connect/disconnect — and "Pair" lists
// nearby unpaired devices, with the scan button in the header. Forgetting
// lives on the Devices rows as a trash button that only appears while the
// row is hovered, so the everyday view never shows a "forget" icon next to
// a device someone's actively using until they point at it.
ColumnLayout {
    id: root
    spacing: 24

    readonly property bool hasKnown: Bluetooth.devices
        && Bluetooth.devices.values.some(d => d.paired)
    readonly property bool hasNearby: Bluetooth.devices
        && Bluetooth.devices.values.some(d => !d.paired)

    // Device currently mid-disconnect on the way to being forgotten.
    // forget() only fires once BlueZ confirms the link actually dropped, so
    // a connected device isn't yanked out from under an active session —
    // just removed as soon as it's safe to.
    property var pendingForget: null
    Connections {
        target: root.pendingForget
        ignoreUnknownSignals: true
        function onConnectedChanged() {
            if (root.pendingForget && !root.pendingForget.connected) {
                root.pendingForget.forget()
                root.pendingForget = null
            }
        }
    }
    function forgetDevice(device) {
        if (device.connected) {
            root.pendingForget = device
            device.disconnect()
        } else {
            device.forget()
        }
    }

    // Header row in Sound's "Volume …50%" shape: title left, controls right.
    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        Text {
            Layout.fillWidth: true
            text: "Bluetooth"
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: 20
        }
        W.IconButton {
            visible: Bluetooth.powered && pages.current === 1
            icon: "refresh-cw"
            glyphColor: Colors.tideSecondary
            onClicked: Bluetooth.toggleScan()
        }
        W.Toggle {
            checked: Bluetooth.powered
            onToggled: Bluetooth.togglePower()
        }
    }

    ColumnLayout {
        visible: Bluetooth.powered
        Layout.fillWidth: true
        // r4 (Marc): tabs→rows spacing matches Sound's PageBar rhythm (24,
        // commit 3ffae37) — 10 was the old thin-track bar's gap. The two
        // page lists are mutually exclusive, so this spacing only renders
        // between the PageBar and the visible page.
        spacing: 24

        W.PageBar {
            id: pages
            model: ["Devices", "Pair"]
        }

        // Devices page — known devices, tap to connect/disconnect
        ColumnLayout {
            visible: pages.current === 0
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: Bluetooth.devices
                delegate: TideRow {
                    id: known
                    required property var modelData
                    Layout.fillWidth: true
                    visible: modelData.paired
                    icon: modelData.connected ? "bluetooth-connected" : "bluetooth"
                    label: modelData.name
                    active: modelData.connected
                    sub: modelData.connected ? "" : "Not connected"
                    // Hovering previews the consequence of the click, in
                    // destructive red once it would drop a live connection.
                    subHover: modelData.connected ? "Disconnect" : "Connect"
                    subHoverColor: modelData.connected
                        ? Colors.destructive : Colors.accent
                    onClicked: modelData.connected
                        ? modelData.disconnect()
                        : modelData.connect()

                    // TideRow's highlighted already survives the pointer
                    // crossing a trailing button (its HoverHandler), so the
                    // reveal below can't flicker.
                    W.IconButton {
                        // Faded, not hidden: collapsing it reflowed the row under the
                        // cursor. `enabled` reaches IconButton's MouseArea,
                        // so the invisible button takes no clicks.
                        readonly property bool shown: known.highlighted
                        enabled: shown
                        opacity: shown ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }
                        icon: "trash"
                        glyphColor: Colors.destructive
                        onClicked: root.forgetDevice(known.modelData)
                    }
                }
            }
            W.EmptyRow {
                visible: !root.hasKnown
                text: "No known devices"
            }
        }

        // Pair page — nearby unpaired devices
        ColumnLayout {
            visible: pages.current === 1
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: Bluetooth.devices
                delegate: TideRow {
                    id: nearby
                    required property var modelData
                    Layout.fillWidth: true
                    visible: !modelData.paired
                    icon: "bluetooth"
                    label: modelData.name
                    sub: modelData.pairing ? "Pairing…" : "Pair"
                    onClicked: modelData.pair()

                    // Once a fresh pair succeeds, trust the device (so it
                    // reconnects on its own later) and connect right away.
                    Connections {
                        target: nearby.modelData
                        function onPairedChanged() {
                            if (nearby.modelData.paired) {
                                nearby.modelData.trusted = true
                                nearby.modelData.connect()
                            }
                        }
                    }
                }
            }
            W.EmptyRow {
                visible: !root.hasNearby
                text: Bluetooth.scanning ? "Searching…" : "No nearby devices"
            }
        }
    }
}
