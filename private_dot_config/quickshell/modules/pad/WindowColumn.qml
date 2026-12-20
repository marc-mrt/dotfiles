import QtQuick
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../ui" as W

// Live windows on the current workspace, in the switcher's reading order.
// This stays inside padWin so it cannot introduce a second focus target.
Item {
    id: root

    property var windows: []
    readonly property int workspaceId: Hyprland.focusedWorkspace
        ? Hyprland.focusedWorkspace.id : 0
    readonly property var thumbnailCards: {
        const cards = []
        for (let i = 0; i < thumbRepeater.count; ++i)
            cards.push(thumbRepeater.itemAt(i))
        return cards
    }

    function refresh() {
        root.windows = []
        listProc.running = true
    }

    function activate(address) {
        Hypr.focusWindow(address)
        PadState.close()
    }

    Connections {
        target: PadState
        function onShownChanged() {
            if (PadState.shown)
                root.refresh()
        }
    }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (PadState.shown)
                root.refresh()
        }
    }

    Process {
        id: listProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let clients = []
                try {
                    clients = JSON.parse(text)
                } catch (e) {
                    clients = []
                }
                // Same filter and stable reading order as the switcher; its
                // selection/visibility state deliberately stays untouched.
                const groups = SwitcherState._buildGroups(clients)
                const group = groups.find(g => g.wsId === root.workspaceId)
                root.windows = group ? group.windows : []
            }
        }
    }

    Item {
        id: carrier
        width: root.width
        height: root.height
        x: PadState.shown ? 0 : -(root.width + 24)
        Behavior on x {
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }

        Column {
            y: Math.round((root.height - height) / 2)
            width: root.width
            spacing: Metrics.tideGap

            Repeater {
                id: thumbRepeater
                model: root.windows

                W.Card {
                    id: thumb
                    required property var modelData
                    width: Metrics.tideThumbWidth
                    height: Metrics.tideThumbHeight
                    tide: true
                    hot: ma.containsMouse || ma.pressed
                    clip: true

                    ScreencopyView {
                        anchors.fill: parent
                        live: true
                        captureSource: Hypr.waylandHandle(thumb.modelData.address)
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 40
                        color: Qt.rgba(0, 0, 0, 0.55)

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            text: thumb.modelData.title || "Window"
                            color: Colors.tideLabel
                            font.family: "Inter"
                            font.pixelSize: Metrics.tideLabelSmall
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: thumb.radius
                        color: "transparent"
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, thumb.hot ? 0.40 : 0.14)
                    }

                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.activate(thumb.modelData.address)
                    }
                }
            }
        }
    }
}
