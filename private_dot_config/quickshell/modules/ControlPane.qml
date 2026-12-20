import QtQuick
import QtQuick.Window
import Quickshell
import "../config"
import "../services"
import "./controlpane" as Parts
import "./controlpane/layout.js" as PaneLayout
import "../services/readings.js" as Readings
import "./controlpane/gridWalk.js" as GridWalk
import "./ui" as W

// Control Pane content — the Tide grid: a big clock + date above a centred 2x2
// cluster of four big cards (Bluetooth, Network, Sound, System), painted
// straight over the desktop with no slab behind. Geometry comes from the
// screen (modules/controlpane/layout.js, tokens in config/Metrics.qml); the
// power rail (modules/controlpane/Rail.qml) and shortcut strip (modules/controlpane/Strip.qml)
// sit in the rects it computes. A big or small card morphs into the panel host;
// typing puts Search over a dimmed grid. Window/positioning chrome lives in
// shell.qml. Notifications live outside the Control Pane (NotificationStack.qml).
Item {
    id: root

    // Close as soon as the compositor gives focus to anything else. This
    // only became necessary once the Control Pane turned into a real toplevel
    // (shell.qml): it's pinned and screen-sized, so a window spawning or
    // being picked behind it would end up focused but completely covered,
    // with the Control Pane still swallowing every click. A layer surface never had
    // this problem because it was never in the running for focus.
    //
    // everActive guards the gap between mapping and Hyprland actually
    // focusing us — without it the Control Pane would see its own not-yet-focused
    // state on open and immediately close itself again.
    property bool everActive: false

    // The open/close sequence; shell.qml keeps the window mapped on
    // `mapped`. See modules/controlpane/Lifecycle.qml for the phases.
    readonly property bool mapped: lifecycle.mapped

    Parts.Lifecycle {
        id: lifecycle
        shown: ControlPaneState.shown
        composed: windowColumn.composed
        copiesReady: windowColumn.copiesReady
        clients: windowColumn.clients
        monitorId: windowColumn.targetMonitor.id ?? -1
        focusAddress: windowColumn.activeAddress
    }

    // The Grid's cards by size, for the keyboard walk and the blur regions
    // (the small cards include the hidden brightness card when absent).
    readonly property var bigCards: bigCardRepeater.count === 4
        ? [bigCardRepeater.itemAt(0), bigCardRepeater.itemAt(1),
           bigCardRepeater.itemAt(2), bigCardRepeater.itemAt(3)] : []
    property alias mediumCards: rail.cards
    property alias smallCards: strip.cards
    property alias panelHostItem: panelHost
    property alias workspaceItems: windowColumn.entryCards
    // Tray circles stay out of the blur. Compositor blur is all-or-nothing: a card takes its region only while
    // fully opaque, so a fade never shows a full-strength blur box around a
    // faint card.
    readonly property var blurCards: {
        const grid = stage.opacity === 1 && cluster.opacity === 1
            && rail.opacity === 1 && strip.opacity === 1
            ? root.bigCards.concat(root.mediumCards, root.smallCards) : []
        // The panel host hosts every panel, search included: one region
        // tracks the morphing card.
        const overlays = ControlPaneState.shown ? [root.panelHostItem] : []
        // Window copies take no blur: a see-through window (a terminal)
        // would show blurred wallpaper where the real one shows it sharp.
        return grid.concat(overlays, root.workspaceItems)
            .filter(item => item && item.visible && item.opacity === 1)
    }

    // Grid geometry, computed from the screen. rail/strip are exposed for
    // the units that draw them.
    readonly property var layout: PaneLayout.compute(root.width, root.height, {
        gap: Metrics.tideGap, tileSide: Metrics.bigCardSide,
        stripTile: Metrics.smallCardSide, stripOffset: Metrics.tideStripOffset,
        clockGap: Metrics.tideClockGap, clockBlockH: Metrics.tideClockBlockH,
        contentLeft: Metrics.tideContentLeft })
    readonly property var railRect: root.layout.rail
    readonly property var stripRect: root.layout.strip

    property string focusedId: ""

    function gridCards() {
        return root.bigCards.concat(root.mediumCards, root.smallCards)
            .filter(item => item && item.visible)
    }

    function gridRects() {
        return root.gridCards().map(item => {
            const pos = item.mapToItem(root, 0, 0)
            return { id: item.gridId, x: pos.x, y: pos.y, w: item.width, h: item.height }
        })
    }

    function sourceItem(id) {
        const cards = root.gridCards()
        for (let i = 0; i < cards.length; ++i) {
            if (cards[i].gridId === id)
                return cards[i]
        }
        return null
    }

    function walkGrid(direction) {
        const rects = root.gridRects()
        if (rects.length > 0)
            root.focusedId = GridWalk.walk(rects, root.focusedId, direction)
    }

    function activateFocused() {
        const item = root.sourceItem(root.focusedId)
        if (!item)
            return
        if (root.bigCards.indexOf(item) !== -1)
            ControlPaneState.togglePanel(item.gridId)
        else if (root.mediumCards.indexOf(item) !== -1)
            rail.activate(item.gridId)
        else
            strip.activate(item.gridId)
    }

    // Keys go to the open Panel (PanelHost routes them to its body), or
    // walk the Grid.
    function moveSelection(delta) {
        if (ControlPaneState.panel !== "")
            panelHost.moveSelection(delta)
        else
            root.walkGrid(delta < 0 ? "up" : "down")
    }

    function nudge(delta) {
        if (ControlPaneState.panel !== "")
            return panelHost.nudge(delta)
        if (root.focusedId === "brightness") {
            const slider = root.sourceItem("brightness")
            if (slider) {
                slider.nudge(delta)
                return true
            }
        }
        root.walkGrid(delta < 0 ? "left" : "right")
        return true
    }

    function activateSelected() {
        if (ControlPaneState.panel !== "")
            panelHost.activateSelected()
        else
            root.activateFocused()
    }

    function escapePressed() {
        // During the return flight a second Esc must not close the Control Pane.
        if (panelHost.closing)
            return
        if (ControlPaneState.panel !== "")
            ControlPaneState.closePanel()
        else
            ControlPaneState.close()
    }

    // The state line under a big card's label, by its Panel id.
    function bigCardState(panel) {
        switch (panel) {
        case "bluetooth": {
            if (!Bluetooth.powered)
                return "Off"
            const dev = Bluetooth.devices
                ? Bluetooth.devices.values.find(d => d.connected) : null
            if (!dev)
                return "No device"
            return dev.batteryAvailable
                ? dev.name + " · " + Math.round(dev.battery * 100) + "%" : dev.name
        }
        case "network":
            if (Network.ethernetConnected)
                return "Ethernet · ↓ " + Readings.formatRate(Network.rxRate)
            if (Network.wifiEnabled && Network.connected)
                return Network.activeSsid + " · ↓ " + Readings.formatRate(Network.rxRate)
            return Network.wifiEnabled ? "Disconnected" : "Wi-Fi off"
        case "sound":
            return Audio.muted ? "Muted · " + Audio.volume + "%" : Audio.volume + "%"
        case "system": {
            const load = SystemStats.loadAvg.split(" ")[0]
            return "Load " + (load || "–") + (SystemStats.cpuTempC > 0
                ? " · " + Math.round(SystemStats.cpuTempC) + " °C" : "")
        }
        }
        return ""
    }

    // Back to the bare grid. Runs once the exit fade is over (and again on
    // open, for a Control Pane reopened mid-fade) rather than the moment the Control Pane
    // closes, so nothing collapses under the fade. Keyboard focus starts
    // empty on every open and every return from a panel/search.
    function reset() {
        ControlPaneState.closePanel()
        keyCatcher.text = ""
        root.focusedId = ""
        panelHost.reset()
    }

    readonly property bool windowActive: root.Window.active
    onWindowActiveChanged: {
        if (root.windowActive)
            root.everActive = true
        else if (root.everActive)
            ControlPaneState.close()
    }

    // Reset to a clean grid every time the Control Pane closes, so it never reopens
    // mid-search or mid-panel (SUPER+SPACE/SUPER+Tab always land exactly
    // where ControlPaneState.toggle() asked).
    Connections {
        target: ControlPaneState
        function onShownChanged() {
            if (!ControlPaneState.shown) {
                root.everActive = false
                Notifications.clearSelection()
            } else {
                root.reset()
                // Reopened mid-fade the window never lost focus, so there
                // is no activation edge left to set this.
                root.everActive = root.windowActive
            }
        }
    }

    // ControlPaneState.panel is the single source of truth for which Panel
    // is open, "search" included — every id resolves to its grid card (the
    // Search small card for "search") and the panel host morphs out of it.
    Connections {
        target: ControlPaneState
        function onQueryChanged() {
            if (ControlPaneState.query === "")
                keyCatcher.text = ""
        }
        function onPanelChanged() {
            const id = ControlPaneState.panel
            root.focusedId = ""
            if (id === "") {
                panelHost.close()
                return
            }
            const source = root.sourceItem(id)
            if (!source) {
                panelHost.reset()
                ControlPaneState.closePanel()
                return
            }
            const pos = source.mapToItem(root, 0, 0)
            panelHost.openFrom({ x: pos.x, y: pos.y, width: source.width, height: source.height },
                id, source.label, source.icon)
        }
    }

    // Click outside any card: fully close the Control Pane.
    MouseArea {
        anchors.fill: parent
        onClicked: ControlPaneState.close()
    }

    // Always focused while the Control Pane is shown, so Escape works from any
    // view. Typing always means "search": it morphs the strip's Search
    // small card into the panel host.
    TextInput {
        id: keyCatcher
        visible: false
        focus: ControlPaneState.shown
        Keys.onEscapePressed: root.escapePressed()
        Keys.onUpPressed: root.moveSelection(-1)
        Keys.onDownPressed: root.moveSelection(1)
        Keys.onLeftPressed: (event) => event.accepted = root.nudge(-1) === true
        Keys.onRightPressed: (event) => event.accepted = root.nudge(1) === true
        // A notification selection (Tab, below) takes over Enter the same
        // way it takes over Backspace/Delete — whichever thing Tab last
        // pointed at is what the other keys act on.
        Keys.onReturnPressed: {
            if (Notifications.selectedGroupId !== -1)
                Notifications.activateSelected()
            else
                root.activateSelected()
        }
        // Tab/Shift+Tab cycle the notification stack rather than doing
        // normal focus-chain traversal, since this is the only focusable
        // item in the Control Pane anyway. Backspace/Delete only dismiss the
        // selected notification instead of editing the search text while
        // one is actually selected.
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Tab) {
                if (event.modifiers & Qt.ShiftModifier)
                    Notifications.selectPrev()
                else
                    Notifications.selectNext()
                event.accepted = true
            } else if (Notifications.selectedGroupId !== -1
                    && (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete)) {
                Notifications.dismissSelected()
                event.accepted = true
            }
        }
        onTextEdited: {
            ControlPaneState.query = text
            if (text.length > 0)
                ControlPaneState.panel = "search"
            else if (ControlPaneState.panel === "search")
                ControlPaneState.panel = ""
        }
    }

    // Everything visible lives under `stage`, which carries the open/close
    // pop. Starts at rest (0 / 0.96) so the first mapped frame already
    // reads as mid-animation in; the way out is the same pop reversed and
    // quicker — focus only returns to the window underneath once this
    // surface unmaps, so the exit must not linger.
    Item {
        id: stage
        anchors.fill: parent
        // Last step of the open: after the copies have flown into the list.
        readonly property bool up: lifecycle.gridUp
        opacity: stage.up ? 1 : 0
        scale: stage.up ? 1 : 0.96
        transformOrigin: Item.Center
        Behavior on opacity { NumberAnimation { duration: lifecycle.fadeMs; easing.type: Metrics.easingStandard } }
        Behavior on scale { NumberAnimation { duration: lifecycle.fadeMs; easing.type: Metrics.easingStandard } }
        onOpacityChanged: {
            if (stage.opacity === 0 && !ControlPaneState.shown)
                root.reset()
        }

        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }

        Column {
            x: root.layout.clock.x
            y: root.layout.clock.y
            width: root.layout.clock.width
            height: root.layout.clock.height
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.date, "HH:mm")
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: Metrics.tideClock
                font.weight: Font.Bold   // Inter Bold, as hyprlock
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.date, "dddd d MMMM")
                color: Colors.alpha(Colors.accent, 0.70)
                font.family: "Inter"
                font.pixelSize: Metrics.tideDate
            }
        }

        // The 2x2 cluster. Itself transparent; the big cards are the cards.
        Item {
            id: cluster
            x: root.layout.cluster.x
            y: root.layout.cluster.y
            width: root.layout.cluster.width
            height: root.layout.cluster.height
            property real radius: Metrics.tideRadiusTile
            opacity: panelHost.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 75 } }

            Repeater {
                id: bigCardRepeater
                model: [
                    { icon: "bluetooth", label: "Bluetooth", panel: "bluetooth" },
                    { icon: "wifi-high", label: "Network", panel: "network" },
                    { icon: "volume-2", label: "Sound", panel: "sound" },
                    { icon: "settings", label: "System", panel: "system" }
                ]
                W.BigCard {
                    required property var modelData
                    required property int index
                    property string gridId: modelData.panel
                    x: (index % 2) * (Metrics.bigCardSide + Metrics.tideGap)
                    y: Math.floor(index / 2) * (Metrics.bigCardSide + Metrics.tideGap)
                    width: Metrics.bigCardSide
                    height: Metrics.bigCardSide
                    icon: modelData.icon
                    label: modelData.label
                    stateText: root.bigCardState(gridId)
                    barValue: gridId === "sound" ? (Audio.muted ? 0 : Audio.volume / 100) : -1
                    focused: root.focusedId === gridId
                    // The panel host stands in for its source card while it is up;
                    // both at once stack two translucent fills.
                    opacity: panelHost.visible && panelHost.panelId === gridId ? 0 : 1
                    onClicked: ControlPaneState.togglePanel(modelData.panel)

                    Parts.SysReadout {
                        visible: gridId === "system"
                        anchors.right: parent.right
                        anchors.rightMargin: Metrics.tideTilePadding + 4
                        y: Metrics.tideTilePadding
                    }
                    Parts.CpuChart {
                        visible: gridId === "system"
                        history: SystemStats.cpuHistory
                    }
                }
            }
        }

        // The power rail beside the cluster and the shortcut strip below
        // it: own components, laid out from layout.js. They
        // fade with the cluster while a panel morphs above them.
        Parts.Rail {
            id: rail
            x: root.railRect.x
            y: root.railRect.y
            width: root.railRect.width
            height: root.railRect.height
            focusedId: root.focusedId
            opacity: panelHost.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 75 } }
        }
        Parts.Strip {
            id: strip
            x: root.stripRect.x
            y: root.stripRect.y
            focusedId: root.focusedId
            hiddenId: panelHost.visible ? panelHost.panelId : ""
            opacity: panelHost.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 75 } }
        }

        Parts.PanelHost {
            id: panelHost
            panelRect: root.layout.panel
        }
    }

    // Outside stage: live copies keep flying after the grid's short exit
    // fade, and the tray remains above the panelHost.
    Parts.WindowColumn {
        id: windowColumn
        lifecycle: lifecycle
        anchors.fill: parent
        screenName: root.Window.screen ? root.Window.screen.name : ""
        z: 80
    }
    Parts.TrayRow {
        id: trayRow
        opacity: stage.opacity
        // Tray lives at the bottom-left now, top-left before.
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 16
        z: 100
    }
}

