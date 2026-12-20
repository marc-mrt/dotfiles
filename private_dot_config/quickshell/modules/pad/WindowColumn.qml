import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../ui" as W
import "columnStagger.js" as ColumnStagger
import "windowOpacity.js" as WindowOpacity

// Vertical workspace list styled like the SUPER+Tab switcher
// (services/SwitcherState.qml + modules/WindowSwitcher.qml): one card per
// workspace that has windows — plus the focused one, so the accent never
// disappears — each holding that workspace's windows drawn to scale at
// their real tiled positions, the active workspace marked in accent.
// Clicking an entry switches workspace; clicking a window copy focuses it.
//
// The r3 fly-in is kept: each copy starts exactly over its source rect,
// flies into its slot in the list, and closing reverses the same flight;
// the real windows never move. This stays inside padWin so it cannot
// introduce a second focus target.
Item {
    id: root

    property string screenName: ""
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
    // All workspace groups from the switcher's grouping — the full list,
    // not just the focused workspace's windows (r4).
    property var groups: []
    // Geometry plan for entries and copies. Pure tested JS owns all
    // coordinates (same split as the flight interpolation below); QML only
    // renders it.
    readonly property var plan: ColumnStagger.planList(
        root.groups, root.workspaceId, root.targetMonitor, {
            x: 12,
            entryWidth: Metrics.tideThumbWidth,
            cardPad: Metrics.switcherPadding,
            captionGap: Metrics.tideWsCaptionGap,
            captionH: Metrics.tideWsCaptionH,
            canvasMaxH: Metrics.tideWsCanvasMaxH,
            entryGap: Metrics.tideGap,
            containerH: root.height,
            tileGap: Metrics.switcherTileGap
        })
    readonly property var entries: plan.entries
    readonly property var copies: plan.copies
    readonly property var entryCards: {
        const cards = []
        for (let i = 0; i < entryRepeater.count; ++i)
            cards.push(entryRepeater.itemAt(i))
        return cards
    }
    readonly property var thumbnailCards: {
        const cards = []
        for (let i = 0; i < copyRepeater.count; ++i)
            cards.push(copyRepeater.itemAt(i))
        return cards
    }

    function refresh() {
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
            root.groups = []
            return
        }
        // The window that had focus before the pad took it: focus returns to
        // it on close, so its copy lands undimmed.
        let best = null
        for (const c of root.clients) {
            if (c.class !== "org.quickshell" && c.workspace
                    && c.workspace.id === root.workspaceId
                    && (!best || c.focusHistoryID < best.focusHistoryID))
                best = c
        }
        root.activeAddress = best ? best.address : ""
        // Same grouping, filter and stable reading order as the switcher;
        // its selection/visibility state deliberately stays untouched.
        root.groups = SwitcherState._buildGroups(root.clients)
        // Only the first snapshot after opening flies; later refreshes
        // (a workspace appearing, a focus change) rebuild the delegates,
        // which must then sit in their slots instead of flying again.
        if (!root.flown) {
            root.flown = true
            settleTimer.restart()
        }
        // Hide only once the copies show their first captured frame:
        // hiding first left a frame or two of bare wallpaper.
        hideGate.tries = 0
        hideGate.restart()
    }

    Timer {
        id: hideGate
        property int tries: 0
        interval: 16
        repeat: true
        onTriggered: {
            if (!PadState.shown) {
                stop()
                return
            }
            // ~150 ms cap: a window that never delivers a frame must not keep
            // every other real window visible under its copy.
            const cards = root.thumbnailCards
            if (++tries < 10 && (cards.length < root.copies.length
                    || !cards.every(c => c && c.ready)))
                return
            stop()
            root.covered = true
            PadWindowOpacity.hideMonitor(root.clients, root.targetMonitor.id, () => {})
        }
    }

    property string activeAddress: ""
    // True once the copies cover the real windows; Pad.qml holds the grid
    // back until then so nothing of it shows before the windows move.
    property bool covered: false
    // Set shortly after the real windows are back: the copies then clear, so
    // the pad's last frame before unmap is empty. Wayland shows a remapped
    // surface's old buffer for a few frames, which flashed last close's
    // copies on the next open.
    property bool drained: false

    Connections {
        target: PadWindowOpacity
        function onRestoringChanged() {
            if (!PadWindowOpacity.restoring && !PadState.shown)
                drainTimer.restart()
        }
    }
    Timer {
        id: drainTimer
        interval: 80
        onTriggered: root.drained = !PadState.shown
    }

    // True once the open flight is over: new delegates start in their slot.
    property bool flown: false
    property bool settled: false

    Timer {
        id: settleTimer
        interval: ColumnStagger.ENTRY_HOLD_MS + ColumnStagger.ENTRY_MAX_MS
            + ColumnStagger.SLIDE_MS
        onTriggered: root.settled = true
    }

    function activate(address) {
        root.activeAddress = address
        Hypr.focusWindow(address)
        PadState.close()
    }

    // Clicking an entry's empty space: switch workspace and close, like the
    // old dots under the clock did.
    function pickWorkspace(wsId) {
        root.activeAddress = ""
        Hypr.focusWorkspace(wsId)
        PadState.close()
    }

    Connections {
        target: PadState
        function onShownChanged() {
            root.flown = false
            root.settled = false
            root.drained = false
            root.covered = false
            drainTimer.stop()
            settleTimer.stop()
            if (PadState.shown) {
                // A snapshot equal to the last one would not reset the
                // Repeaters (var arrays compare by value), leaving last
                // close's copies parked on the real rects. Start empty.
                root.groups = []
                root.refresh()
            }
            else {
                // Hand focus back now, so the window is already active (no
                // inactive dim or alpha) when it reappears under its copy.
                if (root.activeAddress !== "")
                    Hypr.focusWindow(root.activeAddress)
                PadWindowOpacity.restoreAfter(ColumnStagger.EXIT_SPAN_MS)
            }
        }
    }

    // A hot reload while open recreates this view without a shown edge.
    Component.onCompleted: {
        if (PadState.shown)
            root.refresh()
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

        // Entry cards first: the copies must paint above them.
        Repeater {
            id: entryRepeater
            model: root.entries

            W.Card {
                id: entry
                required property var modelData

                x: entry.modelData.x
                y: entry.modelData.y
                width: entry.modelData.width
                height: entry.modelData.height
                tide: true
                hot: ma.containsMouse || ma.pressed

                // The entries are the list's own surface, not part of the
                // grid's exit pop: they appear with the pad and fade only
                // once the copies have flown back.
                opacity: PadState.shown ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    SequentialAnimation {
                        PauseAnimation {
                            duration: PadState.shown
                                ? 0 : ColumnStagger.EXIT_SPAN_MS
                        }
                        NumberAnimation {
                            duration: PadState.shown
                                ? 0 : ColumnStagger.ENTRY_FADE_MS
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // The switcher's layout canvas: a faint inset field the
                // copies land on, letterboxed to the workspace's window
                // bounds.
                Rectangle {
                    x: entry.modelData.canvasX - entry.x
                    y: entry.modelData.canvasY - entry.y
                    width: entry.modelData.canvasW
                    height: entry.modelData.canvasH
                    radius: Metrics.radiusControl
                    color: Colors.alpha(Colors.text, 0.04)
                }

                Text {
                    x: Metrics.switcherPadding
                    y: entry.modelData.canvasY - entry.y
                        + entry.modelData.canvasH + Metrics.tideWsCaptionGap
                    width: parent.width - 2 * Metrics.switcherPadding
                    height: Metrics.tideWsCaptionH
                    verticalAlignment: Text.AlignVCenter
                    text: "Workspace " + entry.modelData.wsId
                    color: entry.modelData.active ? Colors.accent
                        : Colors.tideSecondary
                    font.family: "Inter"
                    font.pixelSize: Metrics.tideLabelSmall
                }

                // Accent mark for the active workspace, drawn as an overlay
                // above the card fill (the same pattern as the copies'
                // borders, and the switcher's selected tile).
                Rectangle {
                    anchors.fill: parent
                    radius: entry.radius
                    color: "transparent"
                    border.width: entry.modelData.active ? 2 : 1
                    border.color: entry.modelData.active ? Colors.accent
                        : (entry.hot ? entry.tideBorderHot : entry.tideBorder)
                    Behavior on border.color {
                        ColorAnimation { duration: Metrics.durationFast }
                    }
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pickWorkspace(entry.modelData.wsId)
                }
            }
        }

        Repeater {
            id: copyRepeater
            model: root.copies

            W.Card {
                id: thumb
                required property var modelData
                required property int index

                readonly property var sourceRect: thumb.modelData.sourceRect
                readonly property var targetRect: thumb.modelData.slot
                // 0 is the real window rect, 1 is its slot in the workspace
                // entry. QML eases this value; tested JS owns all coordinate
                // interpolation.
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
                    thumb.index, root.copies.length)

                // Creation is the entry trigger because delegates appear when
                // the asynchronous hyprctl snapshot lands after the pad opens.
                // After the open flight, or for another workspace's window,
                // the copy starts in its slot.
                Component.onCompleted: {
                    if (root.settled || !thumb.modelData.flies)
                        thumb.flight = 1
                    else
                        flyIn.restart()
                }

                // At the real rect a flying copy wears the window's own alpha
                // and dim, easing to plain as it lands in its slot.
                // activeAddress keeps its active look while the pad is open
                // (PadWindowOpacity.keepActiveLook) and gets focus back on close.
                readonly property real shade: WindowOpacity.restingShade(
                    thumb.modelData.client.address === root.activeAddress)
                // Copies that never fly appear and fade with their entry.
                // A copy without its first captured frame is only the Card's
                // translucent fill: over the real window it read as a dark
                // full-screen flash on open.
                opacity: root.drained || !capture.hasContent ? 0
                    : thumb.modelData.flies || PadState.shown ? 1 : 0
                Behavior on opacity {
                    enabled: !thumb.modelData.flies
                    SequentialAnimation {
                        PauseAnimation {
                            duration: PadState.shown
                                ? 0 : ColumnStagger.EXIT_SPAN_MS
                        }
                        NumberAnimation {
                            duration: PadState.shown
                                ? 0 : ColumnStagger.ENTRY_FADE_MS
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Connections {
                    target: PadState
                    function onShownChanged() {
                        if (!PadState.shown && thumb.modelData.flies) {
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

                readonly property bool ready: !thumb.modelData.flies || capture.hasContent

                ScreencopyView {
                    id: capture
                    anchors.fill: parent
                    live: true
                    captureSource: Hypr.waylandHandle(
                        thumb.modelData.client.address)
                }
                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: thumb.modelData.flies
                        ? thumb.shade * (1 - thumb.flight) : 0
                }

                // Switcher-style footer: icon + title, only when the slot is
                // tall enough to read it (the switcher uses the same guard).
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Metrics.switcherFooterHeight
                    visible: thumb.height > height * 1.5
                    color: Qt.rgba(0, 0, 0, 0.55)
                    opacity: thumb.flight

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 6

                        IconImage {
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                            source: Hypr.iconForClass(
                                thumb.modelData.client.class || "")
                        }
                        Text {
                            Layout.fillWidth: true
                            text: thumb.modelData.client.title || "Window"
                            color: Colors.tideLabel
                            font.family: "Inter"
                            font.pixelSize: Metrics.tideLabelSmall
                            elide: Text.ElideRight
                        }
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
                    onClicked: root.activate(thumb.modelData.client.address)
                }
            }
        }
    }
}
