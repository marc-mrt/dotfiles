pragma Singleton
import QtQuick
import Quickshell.Hyprland
import "windowGroups.js" as WindowGroups

// SUPER+Tab window switcher — separate from the Control Pane entirely (see
// modules/WindowSwitcher.qml for the card, shell.qml for the toplevel).
//
// Window/workspace data is a fresh services/Windows.qml snapshot per press.
//
// Navigating only moves the highlight; nothing is focused until commit()
// (Enter) or select() (clicking a tile directly). cancel() (Escape /
// click-outside / losing focus) and idleTimer both just close with no
// side effect, since navigation never touched real focus to begin with.
QtObject {
    id: root

    property bool shown: false
    property string selectedAddress: ""

    // Windows.groups as of the last press; cleared on close.
    property var groups: []

    // Flat cycle sequence: every group's windows, in group (workspace)
    // order — this is what SUPER+Tab actually walks through.
    property var order: []

    property bool _busy: false
    // +1 SUPER+Tab, -1 SUPER+SHIFT+Tab; read when the query lands.
    property int _dir: 1
    // Bare-hex address of whatever was actually focused right before this
    // opened, captured synchronously in cycle() below — see there for why
    // this can't just be read back out of the hyprctl snapshot.
    property string _originAddress: ""

    property Connections _windows: Connections {
        target: Windows
        function onRefreshed() {
            if (!root._busy)
                return
            const seq = WindowGroups.cycleOrder(Windows.groups)
            root.groups = Windows.groups
            root.order = seq
            if (seq.length === 0) {
                root.selectedAddress = ""
            } else {
                const cur = seq.indexOf(root.selectedAddress)
                if (cur !== -1) {
                    root.selectedAddress = seq[(cur + root._dir + seq.length) % seq.length]
                } else if (root._originAddress) {
                    // First open (or the previous selection vanished
                    // mid-cycle) — start from whatever was genuinely
                    // focused before we opened (captured in cycle()),
                    // not this snapshot's own "active" window, which by
                    // now is frequently this overlay itself.
                    const originIdx = seq.indexOf("0x" + root._originAddress)
                    root.selectedAddress = seq[(Math.max(0, originIdx) + root._dir + seq.length) % seq.length]
                } else {
                    root.selectedAddress = seq[0]
                }
            }
            root._busy = false
        }
    }

    // Safety net only, for a SUPER release this window never saw (let go
    // before it had focus). Was 2s, which closed it on anyone holding
    // SUPER to actually read the thumbnails.
    property Timer idleTimer: Timer {
        interval: 10000
        onTriggered: root.close()
    }

    // Called on every SUPER+Tab press. Re-queries hyprctl each time so the
    // groups/order reflect whatever's actually on screen right now, then
    // steps the highlight one further through the sequence. Real focus
    // never moves here — see commit()/select().
    function cycle(dir) {
        if (root._busy)
            return
        root._dir = dir === -1 ? -1 : 1
        if (!root.shown) {
            // Capture what's really focused right now, synchronously,
            // before this overlay maps and Hyprland focuses it instead —
            // by the time the async hyprctl query below resolves, the
            // "currently focused" window it would report is frequently
            // this very switcher, not whatever the user was actually on.
            const active = Hyprland.activeToplevel
            root._originAddress = active ? active.address : ""
        }
        root._busy = true
        root.shown = true
        root.idleTimer.restart()
        Windows.refresh()
    }

    // Enter: focus whatever is currently highlighted.
    function commit() {
        if (!root.shown)
            return
        if (root.selectedAddress)
            Hypr.focusWindow(root.selectedAddress)
        root.close()
    }

    // Clicking a tile: highlight and commit it in one step.
    function select(address) {
        root.selectedAddress = address
        root.commit()
    }

    // Escape / click-outside / focus lost to something else: abort with no
    // side effect, since navigating alone never moved real focus.
    function cancel() {
        root.close()
    }

    function close() {
        root.shown = false
        root.idleTimer.stop()
        root.selectedAddress = ""
        root.groups = []
        root.order = []
        root._originAddress = ""
    }
}
