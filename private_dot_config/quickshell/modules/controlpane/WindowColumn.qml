import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../ui" as W
import "windowList.js" as WindowList

// Vertical workspace list styled like the SUPER+Tab switcher
// (services/SwitcherState.qml + modules/WindowSwitcher.qml): one card per
// workspace that has windows — plus the focused one, so the accent never
// disappears — each holding that workspace's windows drawn to scale at
// their real tiled positions, the active workspace marked in accent.
// Clicking an entry switches workspace; clicking a window copy focuses it.
//
// Each copy starts exactly over its source rect,
// flies into its slot in the list, and closing reverses the same flight;
// the real windows never move. This stays inside controlPaneWin so it cannot
// introduce a second focus target.
Item {
    id: root

    // Phases, flight and visibility come from here; this file only renders.
    required property var lifecycle
    property string screenName: ""
    // This open's Windows snapshot (kept apart from Windows' own, which a
    // switcher press may refresh underneath).
    property var clients: []
    property var monitors: []
    readonly property int workspaceId: Hyprland.focusedWorkspace
        ? Hyprland.focusedWorkspace.id : 0
    readonly property var targetMonitor: {
        const named = monitors.find(m => m.name === root.screenName)
        return named || monitors.find(m => m.focused) || { x: 0, y: 0 }
    }
    // All workspace groups from the switcher's grouping — the full list,
    // not just the focused workspace's windows.
    property var groups: []
    // Geometry plan for entries and copies. Pure tested JS owns all
    // coordinates (same split as the flight interpolation below); QML only
    // renders it.
    readonly property var plan: WindowList.planList(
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
    // The snapshot for this open has landed and its copies exist.
    property bool composed: false
    // Hide the real windows only once every flying copy shows its first
    // captured frame: hiding first left a frame or two of bare wallpaper.
    readonly property bool copiesReady: root.composed
        && root.thumbnailCards.length >= root.copies.length
        && root.thumbnailCards.every(c => c && c.ready)

    function composeWindows() {
        // A process can land after a fast close. Do not start an entry flight
        // into a Control Pane that is already returning to the desktop.
        if (!ControlPaneState.shown) {
            root.groups = []
            return
        }
        root.clients = Windows.clients
        root.monitors = Windows.monitors
        // The window that had focus before the Control Pane took it: focus returns to
        // it on close, so its copy lands undimmed.
        let best = null
        for (const c of root.clients) {
            if (c.class !== "org.quickshell" && c.workspace
                    && c.workspace.id === root.workspaceId
                    && (!best || c.focusHistoryID < best.focusHistoryID))
                best = c
        }
        root.activeAddress = best ? best.address : ""
        root.groups = Windows.groups
        root.composed = true
    }

    property string activeAddress: ""
    function activate(address) {
        root.activeAddress = address
        Hypr.focusWindow(address)
        ControlPaneState.close()
    }

    // Clicking an entry's empty space: switch workspace and close, like the
    // old dots under the clock did.
    function pickWorkspace(wsId) {
        root.activeAddress = ""
        Hypr.focusWorkspace(wsId)
        ControlPaneState.close()
    }

    Connections {
        target: ControlPaneState
        function onShownChanged() {
            if (!ControlPaneState.shown)
                return
            // A snapshot equal to the last one would not reset the
            // Repeaters (var arrays compare by value), leaving last
            // close's copies parked on the real rects. Start empty.
            root.composed = false
            root.groups = []
            Windows.refresh()
        }
    }

    // A hot reload while open recreates this view without a shown edge.
    Component.onCompleted: {
        if (ControlPaneState.shown)
            Windows.refresh()
    }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (ControlPaneState.shown)
                Windows.refresh()
        }
    }

    Connections {
        target: Windows
        function onRefreshed() { root.composeWindows() }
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

                // Fades in with the flights in, out with the flights back.
                opacity: root.lifecycle.listUp ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    NumberAnimation { duration: root.lifecycle.slideMs }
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
                // entry. Flying copies move with the lifecycle's one flight
                // value; another workspace's copy (and one created after the
                // open flight, when flight is already 1) sits in its slot.
                // Tested JS owns all coordinate interpolation.
                readonly property real flight: thumb.modelData.flies
                    ? root.lifecycle.flight : 1
                readonly property var flightRect: WindowList.interpolateRect(
                    thumb.sourceRect, thumb.targetRect, thumb.flight)
                x: thumb.flightRect.x
                y: thumb.flightRect.y
                width: thumb.flightRect.width
                height: thumb.flightRect.height
                tide: true
                hot: ma.containsMouse || ma.pressed
                clip: true

                // At the real rect a flying copy wears the window's own dim,
                // easing to plain as it lands in its slot. The window that
                // had focus keeps its active look while the Control Pane is
                // open (WindowHiding.keepActiveLook), so it gets no shade.
                // ponytail: one shade measured live (real inactive window 162
                // vs raw copy 183 mean luma, dim_strength 0.3,
                // inactive_opacity 0.82); re-measure if those options change.
                readonly property real shade:
                    thumb.modelData.client.address === root.activeAddress ? 0 : 0.12
                // Copies that never fly appear and fade with their entry.
                // A copy without its first captured frame is only the Card's
                // translucent fill: over the real window it read as a dark
                // full-screen flash on open.
                opacity: !root.lifecycle.copiesShown || !capture.hasContent ? 0
                    : thumb.modelData.flies || root.lifecycle.listUp ? 1 : 0
                Behavior on opacity {
                    enabled: !thumb.modelData.flies && root.lifecycle.copiesShown
                    NumberAnimation { duration: root.lifecycle.slideMs }
                }

                readonly property bool ready: !thumb.modelData.flies || capture.hasContent

                ScreencopyView {
                    id: capture
                    anchors.fill: parent
                    // Only the focused workspace's copies (the ones that fly)
                    // stream; other workspaces show one captured frame.
                    live: thumb.modelData.flies
                    captureSource: Hypr.waylandHandle(
                        thumb.modelData.client.address)
                }
                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: thumb.modelData.flies
                        ? thumb.shade * (1 - thumb.flight) : 0
                }

                W.WindowFooter {
                    client: thumb.modelData.client
                    opacity: thumb.flight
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
