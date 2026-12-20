import QtQuick
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../ui" as W
import "columnStagger.js" as ColumnStagger

// Live windows on the current workspace, in the switcher's reading order.
// This stays inside padWin so it cannot introduce a second focus target.
// The whole column never moves: each slot slides in on open (staggered,
// top first) and slides out shrunk on close, within Pad.qml's close hold
// (timing in columnStagger.js).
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
        // The carrier itself is static; all motion is per slot below, so a
        // slot's blur region tracks the item it actually animates (U5).
        width: root.width
        height: root.height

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
                    required property int index
                    width: Metrics.tideThumbWidth
                    height: Metrics.tideThumbHeight
                    tide: true
                    hot: ma.containsMouse || ma.pressed
                    clip: true
                    // Exit shrink pulls the slot into its left edge, the
                    // direction it is already travelling.
                    transformOrigin: Item.Left

                    // The Column owns x/y, so the slide lives in a
                    // transform: layout stays put, blur region follows the
                    // mapped geometry all the same.
                    transform: Translate { id: slide; x: -(thumb.width + 24) }

                    readonly property int inDelay: ColumnStagger.entryDelay(thumb.index)
                    readonly property int outDelay: ColumnStagger.exitDelay(
                        thumb.index, root.windows.length)

                    // Delegates are (re)created when the client list lands
                    // right after the pad opens, so creation is the entry
                    // trigger.
                    Component.onCompleted: slideIn.restart()

                    Connections {
                        target: PadState
                        function onShownChanged() {
                            if (!PadState.shown) {
                                slideIn.stop()
                                slideOut.restart()
                            }
                        }
                    }

                    SequentialAnimation {
                        id: slideIn
                        PauseAnimation { duration: thumb.inDelay }
                        NumberAnimation {
                            target: slide; property: "x"; to: 0
                            duration: ColumnStagger.SLIDE_MS
                            easing.type: Easing.OutCubic
                        }
                    }

                    SequentialAnimation {
                        id: slideOut
                        PauseAnimation { duration: thumb.outDelay }
                        ParallelAnimation {
                            NumberAnimation {
                                target: slide; property: "x"
                                to: -(thumb.width + 24)
                                duration: ColumnStagger.EXIT_SLIDE_MS
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: thumb; property: "scale"; to: 0.85
                                duration: ColumnStagger.EXIT_SLIDE_MS
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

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
                        // r3: same border as every pad surface (Card's tokens);
                    // redrawn above the screencopy, which covers the Card's own.
                    border.color: thumb.hot ? thumb.tideBorderHot : thumb.tideBorder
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
