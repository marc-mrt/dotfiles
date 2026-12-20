import QtQuick
import QtQuick.Window
import Quickshell
import "../config"
import "../services"
import "./pad" as PadViews
import "./pad/padLayout.js" as PadLayout
import "./pad/columnStagger.js" as ColumnStagger
import "./pad/tileState.js" as TileState
import "./pad/gridWalk.js" as GridWalk
import "./ui" as W

// Pad content — the Tide grid: a big clock + date above a centred 2x2
// cluster of four large Tiles (Bluetooth, Network, Sound, System), painted
// straight over the desktop with no slab behind. Geometry comes from the
// screen (modules/pad/padLayout.js, tokens in config/Metrics.qml); the
// power rail (modules/pad/Rail.qml) and shortcut strip (modules/pad/Strip.qml)
// sit in the rects it computes. A tile or strip shortcut morphs into Pane;
// typing puts Search over a dimmed grid. Window/positioning chrome lives in
// shell.qml. Notifications live outside the pad (NotificationStack.qml).
Item {
    id: root

    // Close as soon as the compositor gives focus to anything else. This
    // only became necessary once the pad turned into a real toplevel
    // (shell.qml): it's pinned and screen-sized, so a window spawning or
    // being picked behind it would end up focused but completely covered,
    // with the pad still swallowing every click. A layer surface never had
    // this problem because it was never in the running for focus.
    //
    // everActive guards the gap between mapping and Hyprland actually
    // focusing us — without it the pad would see its own not-yet-focused
    // state on open and immediately close itself again.
    property bool everActive: false

    // True through the grid exit, the copies' return flights and the final
    // scrim fade; shell.qml keeps the window mapped until all have finished.
    readonly property bool fading: stage.opacity > 0 || columnHold.running
        || desktopScrim.opacity > 0

    Timer {
        id: columnHold
        interval: ColumnStagger.HOLD_MS
    }

    // Live card targets for shell.qml's blur regions. `card` remains the
    // always-live cluster target used by unit 1; the other arrays contain
    // actual card Items (including the hidden brightness card when absent),
    // and paneItem/searchItem remain live while their overlays are hidden.
    property alias card: cluster
    readonly property var tiles: tileRepeater.count === 4
        ? [tileRepeater.itemAt(0), tileRepeater.itemAt(1),
           tileRepeater.itemAt(2), tileRepeater.itemAt(3)] : []
    property alias railItems: rail.cards
    property alias stripItems: strip.cards
    property alias paneItem: pane
    property alias searchItem: searchCard
    property alias windowItems: windowColumn.thumbnailCards
    property alias trayItems: trayRow.trayCircles
    // Tray circles are Cards since r3 but stay out of the blur spec.
    // Fading stage cards drop their regions immediately; opaque thumbnails
    // keep blur through exit.
    readonly property var blurCards: {
        const grid = PadState.shown && cluster.opacity === 1
            && rail.opacity === 1 && strip.opacity === 1
            ? root.tiles.concat(root.railItems, root.stripItems) : []
        const overlays = PadState.shown ? [root.paneItem] : []
        if (PanelState.inlineOpen === "search")
            overlays.push(root.searchItem)
        return grid.concat(overlays, root.windowItems)
            .filter(item => item && item.visible)
    }

    // Grid geometry, computed from the screen. rail/strip are exposed for
    // the units that draw them.
    readonly property var layout: PadLayout.compute(root.width, root.height, {
        gap: Metrics.tideGap, tileSide: Metrics.tideTileSide,
        stripTile: Metrics.tideStripTile, stripOffset: Metrics.tideStripOffset,
        clockGap: Metrics.tideClockGap, clockBlockH: Metrics.tideClockBlockH,
        contentLeft: Metrics.tideContentLeft })
    readonly property var railRect: root.layout.rail
    readonly property var stripRect: root.layout.strip

    property string focusedId: ""

    function gridCards() {
        return root.tiles.concat(root.railItems, root.stripItems)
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
        if (root.tiles.indexOf(item) !== -1)
            PanelState.toggleInline(item.gridId)
        else if (root.railItems.indexOf(item) !== -1)
            rail.activate(item.gridId)
        else
            strip.activate(item.gridId)
    }

    function moveSelection(delta) {
        if (PanelState.inlineOpen === "search") {
            if (searchLoader.item)
                searchLoader.item.moveSelection(delta)
        } else if (PanelState.inlineOpen !== "") {
            pane.moveSelection(delta)
        } else {
            root.walkGrid(delta < 0 ? "up" : "down")
        }
    }

    function nudge(delta) {
        if (PanelState.inlineOpen === "search")
            return false
        if (PanelState.inlineOpen !== "")
            return pane.nudge(delta)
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
        if (PanelState.inlineOpen === "search") {
            if (searchLoader.item)
                searchLoader.item.activateSelected()
        } else if (PanelState.inlineOpen !== "") {
            pane.activateSelected()
        } else {
            root.activateFocused()
        }
    }

    function escapePressed() {
        // During the return flight a second Esc must not close the pad.
        if (pane.closing)
            return
        if (PanelState.inlineOpen !== "")
            PanelState.close()
        else
            PadState.close()
    }

    function revealSearchSelection() {
        const view = searchLoader.item
        if (!view || !searchFlick.interactive)
            return
        const top = view.selectionY
        const bottom = top + view.selectionHeight
        if (top < searchFlick.contentY)
            searchFlick.contentY = top
        else if (bottom > searchFlick.contentY + searchFlick.height)
            searchFlick.contentY = bottom - searchFlick.height
    }

    // State line per tile (index = Repeater order: Bluetooth, Network, Sound, System).
    function tileState(i) {
        if (i === 0) {
            if (!Bluetooth.powered)
                return "Off"
            const dev = Bluetooth.devices
                ? Bluetooth.devices.values.find(d => d.connected) : null
            if (!dev)
                return "No device"
            return dev.batteryAvailable
                ? dev.name + " · " + Math.round(dev.battery * 100) + "%" : dev.name
        }
        if (i === 1) {
            if (Network.ethernetConnected)
                return "Ethernet · ↓ " + TileState.formatRate(Network.rxRate)
            if (Network.wifiEnabled && Network.connected)
                return Network.activeSsid + " · ↓ " + TileState.formatRate(Network.rxRate)
            return Network.wifiEnabled ? "Disconnected" : "Wi-Fi off"
        }
        if (i === 2)
            return Audio.muted ? "Muted · " + Audio.volume + "%" : Audio.volume + "%"
        const load = SystemStats.loadAvg.split(" ")[0]
        return "Load " + (load || "–") + (SystemStats.cpuTempC > 0
            ? " · " + Math.round(SystemStats.cpuTempC) + " °C" : "")
    }

    // Back to the bare grid. Runs once the exit fade is over (and again on
    // open, for a pad reopened mid-fade) rather than the moment the pad
    // closes, so nothing collapses under the fade. Keyboard focus starts
    // empty on every open and every return from a panel/search.
    function reset() {
        PanelState.close()
        keyCatcher.text = ""
        root.focusedId = ""
        pane.reset()
    }

    readonly property bool windowActive: root.Window.active
    onWindowActiveChanged: {
        if (root.windowActive)
            root.everActive = true
        else if (root.everActive)
            PadState.close()
    }

    // Reset to a clean grid every time the pad closes, so it never reopens
    // mid-search or mid-panel (SUPER+SPACE/SUPER+Tab always land exactly
    // where PadState.toggle() asked).
    Connections {
        target: PadState
        function onShownChanged() {
            if (!PadState.shown) {
                columnHold.restart()
                root.everActive = false
                Notifications.clearSelection()
            } else {
                columnHold.stop()
                root.reset()
                // Reopened mid-fade the window never lost focus, so there
                // is no activation edge left to set this.
                root.everActive = root.windowActive
            }
        }
    }

    // inlineOpen is the single source of truth for which panel is open,
    // including "search" — whenever it moves away from "search", drop the
    // leftover query too so resuming typing later starts fresh.
    Connections {
        target: PanelState
        function onInlineOpenChanged() {
            const id = PanelState.inlineOpen
            if (id !== "search" && PadState.searchQuery !== "") {
                PadState.searchQuery = ""
                keyCatcher.text = ""
            }
            root.focusedId = ""
            if (id === "") {
                pane.close()
                return
            }
            if (id === "search") {
                pane.reset()
                return
            }
            const source = root.sourceItem(id)
            if (!source) {
                pane.reset()
                PanelState.close()
                return
            }
            const pos = source.mapToItem(root, 0, 0)
            pane.openFrom({ x: pos.x, y: pos.y, width: source.width, height: source.height },
                id, source.label, source.icon)
        }
    }

    // Covers the real windows while their live copies fly out. It stays
    // fully dark through every return flight, then fades before the unmap.
    // Deliberately no blur: the copies must register pixel-on with the real
    // windows at both endpoints, and blurring the whole desktop would only
    // soften that comparison and wash out the grid behind the cards.
    Rectangle {
        id: desktopScrim
        anchors.fill: parent
        color: "black"
        opacity: PadState.shown ? 0.68 : 0
        visible: opacity > 0
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation {
                    duration: PadState.shown ? 0 : ColumnStagger.EXIT_SPAN_MS
                }
                NumberAnimation {
                    duration: PadState.shown
                        ? ColumnStagger.SCRIM_ENTRY_FADE_MS : ColumnStagger.SCRIM_FADE_MS
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // Click outside any card: fully close the pad.
    MouseArea {
        anchors.fill: parent
        onClicked: PadState.close()
    }

    // Always focused while the pad is shown, so Escape works from any
    // view. Typing always means "search": it opens the search card.
    TextInput {
        id: keyCatcher
        visible: false
        focus: PadState.shown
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
        // item in the pad anyway. Backspace/Delete only dismiss the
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
            PadState.searchQuery = text
            if (text.length > 0)
                PanelState.inlineOpen = "search"
            else if (PanelState.inlineOpen === "search")
                PanelState.inlineOpen = ""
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
        opacity: PadState.shown ? 1 : 0
        scale: PadState.shown ? 1 : 0.96
        transformOrigin: Item.Center
        readonly property int popDuration: PadState.shown ? Metrics.durationNormal : Metrics.durationFast
        Behavior on opacity { NumberAnimation { duration: stage.popDuration; easing.type: Metrics.easingStandard } }
        Behavior on scale { NumberAnimation { duration: stage.popDuration; easing.type: Metrics.easingStandard } }
        onOpacityChanged: {
            if (stage.opacity === 0 && !PadState.shown)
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
                font.weight: Font.Bold   // r2: Inter Bold, as hyprlock
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.date, "dddd d MMMM")
                color: Colors.alpha(Colors.accent, 0.70)
                font.family: "Inter"
                font.pixelSize: Metrics.tideDate
            }
            // Workspace position under the clock (r2): dots 1-4, active in
            // accent; picking one switches and closes the pad.
            W.WorkspaceDots {
                anchors.horizontalCenter: parent.horizontalCenter
                onPicked: PadState.close()
            }
        }

        // The 2x2 cluster. Itself transparent; the Tiles are the cards.
        Item {
            id: cluster
            x: root.layout.cluster.x
            y: root.layout.cluster.y
            width: root.layout.cluster.width
            height: root.layout.cluster.height
            property real radius: Metrics.tideRadiusTile
            opacity: pane.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 120 } }

            Repeater {
                id: tileRepeater
                model: [
                    { icon: "bluetooth", label: "Bluetooth", panel: "bluetooth" },
                    { icon: "wifi-high", label: "Network", panel: "network" },
                    { icon: "volume-2", label: "Sound", panel: "volume" },
                    { icon: "settings", label: "System", panel: "system" }
                ]
                W.Tile {
                    required property var modelData
                    required property int index
                    property string gridId: modelData.panel
                    x: (index % 2) * (Metrics.tideTileSide + Metrics.tideGap)
                    y: Math.floor(index / 2) * (Metrics.tideTileSide + Metrics.tideGap)
                    width: Metrics.tideTileSide
                    height: Metrics.tideTileSide
                    icon: modelData.icon
                    label: modelData.label
                    stateText: root.tileState(index)
                    barValue: index === 2 ? (Audio.muted ? 0 : Audio.volume / 100) : -1
                    focused: root.focusedId === gridId
                    onClicked: PanelState.toggleInline(modelData.panel)

                    PadViews.SysReadout {
                        visible: index === 3
                        anchors.right: parent.right
                        anchors.rightMargin: Metrics.tideTilePadding + 4
                        y: Metrics.tideTilePadding
                    }
                    PadViews.CpuChart {
                        visible: index === 3
                        history: SystemStats.cpuHistory
                    }
                }
            }
        }

        // The power rail beside the cluster and the shortcut strip below
        // it (units C): own components, laid out from padLayout.js. They
        // fade with the cluster while a panel morphs above them.
        PadViews.Rail {
            id: rail
            x: root.railRect.x
            y: root.railRect.y
            width: root.railRect.width
            height: root.railRect.height
            focusedId: root.focusedId
            opacity: pane.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        PadViews.Strip {
            id: strip
            x: root.stripRect.x
            y: root.stripRect.y
            focusedId: root.focusedId
            opacity: pane.gridOpacity
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        PadViews.Pane {
            id: pane
            panelRect: root.layout.panel
        }

        // Search is a separate centred card, never a morphing pane. The
        // scrim dims the whole grid and a click outside returns to it.
        Item {
            id: searchOverlay
            anchors.fill: parent
            z: 60
            property bool open: PanelState.inlineOpen === "search"
            visible: open || opacity > 0
            opacity: open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.45)
            }
            MouseArea {
                anchors.fill: parent
                onClicked: PanelState.close()
            }

            W.Card {
                id: searchCard
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.24
                width: Metrics.padSearchWidth
                height: 440
                visible: searchOverlay.visible
                tide: true
                radius: Metrics.tideRadiusPanel
                scale: searchOverlay.open ? 1 : 0.96
                transformOrigin: Item.Center
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                MouseArea { anchors.fill: parent }

                Flickable {
                    id: searchFlick
                    anchors.fill: parent
                    anchors.margins: 24
                    clip: true
                    contentWidth: width
                    contentHeight: searchLoader.height
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    Loader {
                        id: searchLoader
                        width: searchFlick.width
                        height: item ? item.implicitHeight : 0
                        active: searchOverlay.open
                        sourceComponent: PadViews.Search {}
                    }
                }
            }
        }
    }

    // Outside stage: live copies keep flying after the grid's short exit
    // fade, and the tray remains above both the pane and search scrim.
    PadViews.WindowColumn {
        id: windowColumn
        anchors.fill: parent
        screenName: root.Window.screen ? root.Window.screen.name : ""
        z: 80
    }
    PadViews.TrayRow {
        id: trayRow
        // r3 (Marc): tray lives at the bottom-left now, top-left before.
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 16
        z: 100
    }

    Connections {
        target: searchLoader.item
        ignoreUnknownSignals: true
        function onSelectionYChanged() { root.revealSearchSelection() }
        function onSelectionHeightChanged() { root.revealSearchSelection() }
    }
}

