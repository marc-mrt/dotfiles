import QtQuick
import QtQuick.Window
import Quickshell
import "../config"
import "../services"
import "./pad" as PadViews
import "./pad/padLayout.js" as PadLayout
import "./pad/tileState.js" as TileState
import "./ui" as W

// Pad content — the Tide grid: a big clock + date above a centred 2x2
// cluster of four large Tiles (Bluetooth, Network, Sound, System), painted
// straight over the desktop with no slab behind. Geometry comes from the
// screen (modules/pad/padLayout.js, tokens in config/Metrics.qml); the
// power rail (modules/pad/Rail.qml) and shortcut strip (modules/pad/Strip.qml)
// sit in the rects it computes.
// Window/positioning chrome lives in shell.qml. Until the in-grid panels
// land, a tile click (or typing, which opens search) shows today's overview
// card centred over the dimmed grid. Notifications live entirely outside the
// pad (see modules/NotificationStack.qml).
Item {
    id: root

    // Search is the only tab that needs more room than a collapsed widget.
    readonly property real cardWidth: PanelState.inlineOpen === "search"
        ? Metrics.padSearchWidth : Metrics.padWidth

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

    // True from the first frame of the open pop until the exit fade has
    // finished; shell.qml keeps the window mapped for exactly that long.
    readonly property bool fading: stage.opacity > 0
    // Blur region target (shell.qml): the whole cluster for now.
    property alias card: cluster

    // Grid geometry, computed from the screen. rail/strip are exposed for
    // the units that draw them.
    readonly property var layout: PadLayout.compute(root.width, root.height, {
        gap: Metrics.tideGap, tileSide: Metrics.tideTileSide,
        stripTile: Metrics.tideStripTile, stripOffset: Metrics.tideStripOffset,
        clockGap: Metrics.tideClockGap, clockBlockH: Metrics.tideClockBlockH,
        contentLeft: Metrics.tideContentLeft })
    readonly property var railRect: root.layout.rail
    readonly property var stripRect: root.layout.strip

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
    // closes, so nothing collapses under the fade.
    function reset() {
        PanelState.close()
        keyCatcher.text = ""
    }

    // Forward a key to the open legacy card; no-op (undefined) when none.
    function legacyCall(name, arg) {
        return legacy.item ? legacy.item[name](arg) : undefined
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

    // inlineOpen is the single source of truth for which panel is open,
    // including "search" — whenever it moves away from "search", drop the
    // leftover query too so resuming typing later starts fresh.
    Connections {
        target: PanelState
        function onInlineOpenChanged() {
            if (PanelState.inlineOpen !== "search" && PadState.searchQuery !== "") {
                PadState.searchQuery = ""
                keyCatcher.text = ""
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
        Keys.onEscapePressed: PadState.close()
        Keys.onUpPressed: root.legacyCall("moveSelection", -1)
        Keys.onDownPressed: root.legacyCall("moveSelection", 1)
        // Sliders and page bars in the open tab; unhandled (search, no
        // tab) falls through to plain cursor movement.
        Keys.onLeftPressed: (event) => event.accepted = root.legacyCall("nudge", -1) === true
        Keys.onRightPressed: (event) => event.accepted = root.legacyCall("nudge", 1) === true
        // A notification selection (Tab, below) takes over Enter the same
        // way it takes over Backspace/Delete — whichever thing Tab last
        // pointed at is what the other keys act on.
        Keys.onReturnPressed: {
            if (Notifications.selectedGroupId !== -1)
                Notifications.activateSelected()
            else
                root.legacyCall("activateSelected")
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
            opacity: legacy.active ? 0.35 : 1
            Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.date, "HH:mm")
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: Metrics.tideClock
                font.weight: Font.Light
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.date, "dddd d MMMM")
                color: Colors.alpha(Colors.accent, 0.70)
                font.family: "Inter"
                font.pixelSize: Metrics.tideDate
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
            opacity: legacy.active ? 0.35 : 1
            Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }

            Repeater {
                // `panel` is the legacy tab each tile opens until in-grid
                // panels land.
                model: [
                    { icon: "bluetooth", label: "Bluetooth", panel: "bluetooth" },
                    { icon: "wifi-high", label: "Network", panel: "network" },
                    { icon: "volume-2", label: "Sound", panel: "volume" },
                    { icon: "settings", label: "System", panel: "system" }
                ]
                W.Tile {
                    required property var modelData
                    required property int index
                    x: (index % 2) * (Metrics.tideTileSide + Metrics.tideGap)
                    y: Math.floor(index / 2) * (Metrics.tideTileSide + Metrics.tideGap)
                    width: Metrics.tideTileSide
                    height: Metrics.tideTileSide
                    icon: modelData.icon
                    label: modelData.label
                    stateText: root.tileState(index)
                    barValue: index === 2 ? (Audio.muted ? 0 : Audio.volume / 100) : -1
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
        // dim with the grid while a legacy panel is open so they never
        // compete with the card.
        PadViews.Rail {
            x: root.railRect.x
            y: root.railRect.y
            width: root.railRect.width
            height: root.railRect.height
            opacity: legacy.active ? 0.35 : 1
            Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }
        }
        PadViews.Strip {
            x: root.stripRect.x
            y: root.stripRect.y
            opacity: legacy.active ? 0.35 : 1
            Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }
        }

        // Today's overview card, only while a tab or search is open:
        // centred over the dimmed grid. Replaced by in-grid panels later.
        Loader {
            id: legacy
            active: PanelState.inlineOpen !== ""
            anchors.centerIn: parent
            width: root.cardWidth
            sourceComponent: W.Card {
                function moveSelection(d) { overviewView.moveSelection(d) }
                function nudge(d) { return overviewView.nudge(d) }
                function activateSelected() { overviewView.activateSelected() }
                height: overviewView.implicitHeight + Metrics.padPaddingTop + Metrics.padPadding
                radius: Metrics.radiusLarge
                // Accent border = "this surface has the compositor's focus",
                // which the pad genuinely does (shell.qml).
                accented: true

                // Click on empty card space: step back to the bare grid.
                MouseArea {
                    anchors.fill: parent
                    onClicked: PanelState.close()
                }
                PadViews.Overview {
                    id: overviewView
                    x: Metrics.padPadding
                    y: Metrics.padPaddingTop
                    width: parent.width - Metrics.padPadding * 2
                }
            }
        }
    }
}
