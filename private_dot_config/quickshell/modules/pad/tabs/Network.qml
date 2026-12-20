import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../services"
import ".." // TideRow lives beside the other panel bodies
import "../../ui" as W

// Panel body behind the Wi-Fi tile, drawn in SoundPanel's row language
// (TideRow): a header row carrying the power toggle, a PageBar switching
// Nearby/Known, and the two inline password prompts.
ColumnLayout {
    id: root
    spacing: 24

    // SSID of the network whose inline password prompt is open ("" = none).
    property string pwPromptSsid: ""
    // Text typed into that prompt. Held here, not in the delegate: a poll that
    // changes signal strengths rebuilds the Nearby rows, and a delegate-owned
    // field would lose what is being typed.
    property string pwText: ""
    // Opening, switching or closing the prompt always starts from empty.
    onPwPromptSsidChanged: pwText = ""
    // UUID of the saved network whose password row is open ("" = none).
    property string pskRowUuid: ""

    // Rescan on open: the polled list reads the cache only, so refresh follows the scan.
    Component.onCompleted: Network.rescan()
    // The revealed password shouldn't outlive the tab that asked for it.
    Component.onDestruction: Network.revealed = ({ uuid: "", psk: "" })

    // Header row in Sound's "Volume …50%" shape: title left, control right.
    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: "Wi-Fi"
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: 20
        }
        W.Toggle {
            checked: Network.wifiEnabled
            onToggled: Network.toggleWifi()
        }
    }

    ColumnLayout {
        visible: Network.wifiEnabled
        Layout.fillWidth: true
        spacing: 10

        W.PageBar {
            id: pages
            model: ["Nearby", "Known"]
        }

        // Nearby — visible networks, strongest first
        ColumnLayout {
            visible: pages.current === 0
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: Network.networks
                delegate: ColumnLayout {
                    id: entry
                    required property var modelData
                    // Looked up once per row; read by the click handler and the lock icon.
                    readonly property string savedUuid: Network.knownUuid(modelData.ssid)
                    Layout.fillWidth: true
                    spacing: 4

                    TideRow {
                        Layout.fillWidth: true
                        icon: entry.modelData.signal >= 70 ? "wifi"
                            : entry.modelData.signal >= 45 ? "wifi-high"
                            : entry.modelData.signal >= 20 ? "wifi-low" : "wifi-zero"
                        // Dim full wifi behind every level, so each reads
                        // as a cutout of one shape — same treatment as the
                        // overview chip (StatusChip's iconBack).
                        iconBack: "wifi"
                        label: entry.modelData.ssid
                        active: entry.modelData.active
                        sub: entry.modelData.active ? ""
                            : entry.modelData.secured ? "Secured" : "Open"
                        // Same action preview as the bluetooth device rows —
                        // Disconnect in destructive red once hovering would
                        // drop the connection.
                        subHover: entry.modelData.active ? "Disconnect" : "Connect"
                        subHoverColor: entry.modelData.active
                            ? Colors.destructive : Colors.accent
                        onClicked: {
                            if (entry.modelData.active)
                                Network.disconnectFrom(entry.modelData.ssid)
                            else if (entry.modelData.secured && entry.savedUuid.length === 0)
                                root.pwPromptSsid = (root.pwPromptSsid === entry.modelData.ssid
                                    ? "" : entry.modelData.ssid)
                            else
                                Network.connectTo(entry.modelData.ssid, "")
                        }

                        W.Icon {
                            visible: entry.modelData.secured
                            // lock-check when a saved profile holds the password
                            name: entry.savedUuid.length > 0 ? "lock-keyhole" : "lock"
                            color: Colors.alpha(Colors.tideSecondary, 0.8)
                            size: 20
                        }
                    }

                    // Inline password prompt for secured networks
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 30
                        Layout.rightMargin: 6
                        Layout.topMargin: 2
                        Layout.bottomMargin: 4
                        visible: root.pwPromptSsid === entry.modelData.ssid
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Metrics.radiusControl
                            color: Colors.alpha(Colors.tideLabel, 0.06)
                            TextInput {
                                id: pwInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: Colors.tideLabel
                                font.family: "Inter"
                                font.pixelSize: 15
                                echoMode: TextInput.Password
                                clip: true
                                focus: root.pwPromptSsid === entry.modelData.ssid
                                // Seeded once (not bound) so typing doesn't break it;
                                // a rebuilt delegate for the open prompt restores the
                                // text, and `focus` above restores the cursor.
                                Component.onCompleted: if (root.pwPromptSsid === entry.modelData.ssid) text = root.pwText
                                onTextChanged: if (root.pwPromptSsid === entry.modelData.ssid) root.pwText = text
                                Connections {
                                    target: root
                                    // Drop text left from an earlier prompt on this row.
                                    function onPwPromptSsidChanged() { pwInput.text = "" }
                                }
                                onAccepted: {
                                    Network.connectTo(entry.modelData.ssid, text)
                                    root.pwPromptSsid = ""
                                    text = ""
                                }
                            }
                        }
                        Rectangle {
                            implicitWidth: 70
                            implicitHeight: 34
                            radius: Metrics.radiusControl
                            // Lightened rather than tinted: a faint overlay is
                            // invisible on an accent-filled button.
                            color: connectMa.containsMouse
                                ? Qt.lighter(Colors.accent, 1.2) : Colors.accent
                            Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
                            Text {
                                anchors.centerIn: parent
                                text: "Connect"
                                color: Colors.tideFillTop
                                font.family: "Inter"
                                font.pixelSize: 15
                            }
                            MouseArea {
                                id: connectMa
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    Network.connectTo(entry.modelData.ssid, pwInput.text)
                                    root.pwPromptSsid = ""
                                    pwInput.text = ""
                                }
                            }
                        }
                    }
                }
            }
        }

        // Known — saved networks in autoconnect priority order, top first.
        // Manage-only: connecting happens on Nearby (or by autoconnect), so a
        // row click does nothing.
        ColumnLayout {
            visible: pages.current === 1
            Layout.fillWidth: true
            spacing: 10

            Repeater {
                model: Network.known
                delegate: ColumnLayout {
                    id: saved
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 4

                    TideRow {
                        Layout.fillWidth: true
                        icon: "wifi"
                        label: saved.modelData.name
                        active: saved.modelData.active
                        sub: saved.modelData.active ? ""
                            : saved.modelData.autoconnect ? "Auto" : "Manual"

                        // Dimmed rather than hidden at the ends, so the
                        // controls stay in columns down the list.
                        W.IconButton {
                            icon: "chevron-up"
                            glyphColor: Colors.tideSecondary
                            enabled: saved.index > 0
                            opacity: enabled ? 1 : 0.3
                            onClicked: Network.move(saved.modelData.uuid, -1)
                        }
                        W.IconButton {
                            icon: "chevron-down"
                            glyphColor: Colors.tideSecondary
                            enabled: saved.index < Network.known.length - 1
                            opacity: enabled ? 1 : 0.3
                            onClicked: Network.move(saved.modelData.uuid, 1)
                        }
                        W.Toggle {
                            checked: saved.modelData.autoconnect
                            onToggled: Network.setAutoconnect(saved.modelData.uuid, !saved.modelData.autoconnect)
                        }
                        W.IconButton {
                            readonly property bool open: root.pskRowUuid === saved.modelData.uuid
                            icon: open ? "eye-off" : "eye"
                            glyphColor: Colors.tideSecondary
                            onClicked: {
                                if (!open)
                                    Network.revealPassword(saved.modelData.uuid)
                                root.pskRowUuid = open ? "" : saved.modelData.uuid
                            }
                        }
                        W.IconButton {
                            icon: "trash"
                            glyphColor: Colors.destructive
                            onClicked: Network.forget(saved.modelData.uuid)
                        }
                    }

                    // Revealed password, editable; same look as Nearby's prompt
                    RowLayout {
                        id: pskRow
                        Layout.fillWidth: true
                        Layout.leftMargin: 30
                        Layout.rightMargin: 6
                        Layout.topMargin: 2
                        Layout.bottomMargin: 4
                        visible: root.pskRowUuid === saved.modelData.uuid
                        spacing: 6

                        function save() {
                            if (pskInput.text.length > 0)
                                Network.setPassword(saved.modelData.uuid, pskInput.text)
                            root.pskRowUuid = ""
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Metrics.radiusControl
                            color: Colors.alpha(Colors.tideLabel, 0.06)
                            TextInput {
                                id: pskInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: Colors.tideLabel
                                font.family: "Inter"
                                font.pixelSize: 15
                                clip: true
                                focus: root.pskRowUuid === saved.modelData.uuid
                                text: Network.revealed.uuid === saved.modelData.uuid ? Network.revealed.psk : ""
                                onAccepted: pskRow.save()
                            }
                        }
                        Rectangle {
                            implicitWidth: 70
                            implicitHeight: 34
                            radius: Metrics.radiusControl
                            color: saveMa.containsMouse
                                ? Qt.lighter(Colors.accent, 1.2) : Colors.accent
                            Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
                            Text {
                                anchors.centerIn: parent
                                text: "Save"
                                color: Colors.tideFillTop
                                font.family: "Inter"
                                font.pixelSize: 15
                            }
                            MouseArea {
                                id: saveMa
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: pskRow.save()
                            }
                        }
                    }
                }
            }
            W.EmptyRow {
                visible: Network.known.length === 0
                text: "No saved networks"
            }
        }
    }
}
