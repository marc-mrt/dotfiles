import QtQuick
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../ui" as W
import "columnStagger.js" as ColumnStagger

// Live copies of the current workspace's real windows. Each copy starts
// exactly over its source rect, then flies into the switcher's reading-order
// column. Closing reverses the same flight; the real windows never move.
// This stays inside padWin so it cannot introduce a second focus target.
Item {
    id: root

    property string screenName: ""
    property var windows: []
    property var clients: []
    property var monitors: []
    property bool clientsReady: false
    property bool monitorsReady: false
    readonly property int workspaceId: Hyprland.focusedWorkspace
        ? Hyprland.focusedWorkspace.id : 0
    readonly property var targetMonitor: {
        const named = monitors.find(m => m.name === root.screenName)
        return named || monitors.find(m => m.focused) || { x: 0, y: 0 }
    }
    readonly property var thumbnailCards: {
        const cards = []
        for (let i = 0; i < thumbRepeater.count; ++i)
            cards.push(thumbRepeater.itemAt(i))
        return cards
    }

    function refresh() {
        root.windows = []
        root.clientsReady = false
        root.monitorsReady = false
        listProc.running = true
        monitorProc.running = true
    }

    function composeWindows() {
        if (!root.clientsReady || !root.monitorsReady)
            return
        // A process can land after a fast close. Do not start an entry flight
        // into a pad that is already returning to the desktop.
        if (!PadState.shown) {
            root.windows = []
            return
        }
        // Same filter and stable reading order as the switcher; its
        // selection/visibility state deliberately stays untouched.
        const groups = SwitcherState._buildGroups(root.clients)
        const group = groups.find(g => g.wsId === root.workspaceId)
        root.windows = group ? group.windows : []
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
                try {
                    root.clients = JSON.parse(text)
                } catch (e) {
                    root.clients = []
                }
                root.clientsReady = true
                root.composeWindows()
            }
        }
    }

    Process {
        id: monitorProc
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.monitors = JSON.parse(text)
                } catch (e) {
                    root.monitors = []
                }
                root.monitorsReady = true
                root.composeWindows()
            }
        }
    }

    Item {
        id: carrier
        anchors.fill: parent

        Repeater {
            id: thumbRepeater
            model: root.windows

            W.Card {
                id: thumb
                required property var modelData
                required property int index

                readonly property var sourceRect: ColumnStagger.mapClientRect(
                    thumb.modelData, root.targetMonitor)
                readonly property var targetRect: {
                    const count = root.windows.length
                    const stackHeight = count * Metrics.tideThumbHeight
                        + Math.max(0, count - 1) * Metrics.tideGap
                    return Qt.rect(12,
                        (root.height - stackHeight) / 2
                            + thumb.index * (Metrics.tideThumbHeight + Metrics.tideGap),
                        Metrics.tideThumbWidth, Metrics.tideThumbHeight)
                }
                // 0 is the real window rect, 1 is the column slot. QML eases
                // this value; tested JS owns all coordinate interpolation.
                property real flight: 0
                readonly property var flightRect: ColumnStagger.interpolateRect(
                    thumb.sourceRect, thumb.targetRect, thumb.flight)
                x: thumb.flightRect.x
                y: thumb.flightRect.y
                width: thumb.flightRect.width
                height: thumb.flightRect.height
                tide: true
                hot: ma.containsMouse || ma.pressed
                clip: true

                readonly property int inDelay: ColumnStagger.entryDelay(thumb.index)
                readonly property int outDelay: ColumnStagger.exitDelay(
                    thumb.index, root.windows.length)

                // Creation is the entry trigger because delegates appear when
                // the asynchronous hyprctl snapshot lands after the pad opens.
                Component.onCompleted: flyIn.restart()

                Connections {
                    target: PadState
                    function onShownChanged() {
                        if (!PadState.shown) {
                            flyIn.stop()
                            flyOut.restart()
                        }
                    }
                }

                SequentialAnimation {
                    id: flyIn
                    PauseAnimation {
                        duration: ColumnStagger.ENTRY_HOLD_MS + thumb.inDelay
                    }
                    NumberAnimation {
                        target: thumb; property: "flight"; to: 1
                        duration: ColumnStagger.SLIDE_MS
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    id: flyOut
                    PauseAnimation { duration: thumb.outDelay }
                    NumberAnimation {
                        target: thumb; property: "flight"; to: 0
                        duration: ColumnStagger.EXIT_SLIDE_MS
                        easing.type: Easing.OutCubic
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
                    opacity: thumb.flight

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
                    opacity: thumb.flight
                    // Redrawn above the screencopy, which covers the Card's own.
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
