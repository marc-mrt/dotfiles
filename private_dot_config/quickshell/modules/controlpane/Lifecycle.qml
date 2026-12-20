import QtQuick
import Quickshell.Hyprland
import "../../services"

// The Control Pane's open and close sequence, as one explicit phase.
// Everything else binds to `phase` (or the flags derived from it) instead of
// keeping its own timers: shell.qml maps the window on `mapped`, the Grid
// fades on `gridUp`, the Window list's entries on `listUp`, and every flying
// copy moves with `flight`.
//
//   open:  closed → capturing → flyingIn → open
//   close: open → gridOut → flyingBack → restoring → draining → closed
//
// capturing  copies sit exactly over their real windows until each shows a
//            frame (capped), so hiding the windows never reveals wallpaper.
// flyingIn   real windows hidden; copies fly into the list.
// open       the Grid fades in over the list.
// gridOut    the Grid fades out first, …
// flyingBack … then the copies fly back over their windows.
// restoring  real windows back under the copies (WindowHiding.restore).
// draining   copies cleared, so the last frame before unmap is empty:
//            Wayland shows a remapped surface's old buffer for a few frames,
//            which flashed last close's copies on the next open.
//
// Opening from any closing phase starts again at capturing.
QtObject {
    id: root

    // ── inputs, bound by ControlPane.qml ──
    property bool shown: false
    // The window snapshot has landed and the copies exist.
    property bool composed: false
    // Every flying copy shows its first captured frame.
    property bool copiesReady: false
    property var clients: []
    property int monitorId: -1
    // Where focus goes back on close.
    property string focusAddress: ""

    // ── timings ──
    readonly property int slideMs: 150
    readonly property int fadeMs: 100
    // A window that never delivers a frame must not keep every other real
    // window visible under its copy.
    readonly property int captureCapMs: 150
    readonly property int restoreMs: 80
    readonly property int drainMs: 40

    // ── outputs ──
    property string phase: "closed"
    readonly property bool mapped: phase !== "closed"
    readonly property bool gridUp: phase === "open"
    readonly property bool listUp: phase === "flyingIn" || phase === "open"
        || phase === "gridOut"
    readonly property bool copiesShown: phase !== "draining" && phase !== "closed"
    // 0 = every flying copy on its real window, 1 = in its slot in the list.
    property real flight: 0

    onShownChanged: shown ? begin() : end()
    onComposedChanged: {
        if (composed && phase === "capturing")
            step.go("cover", captureCapMs)
    }
    onCopiesReadyChanged: {
        if (copiesReady && composed && phase === "capturing")
            cover()
    }
    // New windows while open (a workspace switch re-snapshots) hide too.
    onClientsChanged: {
        if (phase === "flyingIn" || phase === "open")
            WindowHiding.hide(clients, monitorId)
    }

    function begin() {
        step.stop()
        // Before the window maps and takes focus: keep the focused window's
        // active look, or it visibly dims before its copy covers it.
        const active = Hyprland.activeToplevel
        if (active)
            WindowHiding.keepActiveLook(active.address)
        fly(0, 0)
        phase = "capturing"
        if (composed && copiesReady)
            cover()
        else if (composed)
            step.go("cover", captureCapMs)
    }

    function cover() {
        WindowHiding.hide(clients, monitorId)
        phase = "flyingIn"
        fly(1, slideMs)
        step.go("open", slideMs)
    }

    function end() {
        step.stop()
        WindowHiding.cancel()
        // Focus goes back now, so the window is already active (no inactive
        // dim or alpha) when it reappears under its copy. No cursor warp.
        if (focusAddress !== "")
            Hypr.focusWindowNoWarp(focusAddress)
        if (phase === "capturing") {
            restore()
        } else {
            phase = "gridOut"
            step.go("flyingBack", fadeMs)
        }
    }

    function restore() {
        WindowHiding.restore()
        phase = "restoring"
        step.go("draining", restoreMs)
    }

    function fly(to, ms) {
        flightAnim.stop()
        if (ms === 0) {
            flight = to
            return
        }
        flightAnim.to = to
        flightAnim.duration = ms
        flightAnim.start()
    }

    // One timer drives every timed step; `next` names where it lands.
    property Timer step: Timer {
        property string next: ""
        function go(target, ms) {
            next = target
            interval = ms
            restart()
        }
        onTriggered: {
            switch (next) {
            case "cover":
                root.cover()
                break
            case "open":
                root.phase = "open"
                break
            case "flyingBack":
                root.phase = "flyingBack"
                root.fly(0, root.slideMs)
                go("restore", root.slideMs)
                break
            case "restore":
                root.restore()
                break
            case "draining":
                root.phase = "draining"
                go("closed", root.drainMs)
                break
            case "closed":
                root.phase = "closed"
                break
            }
        }
    }

    property NumberAnimation flightAnim: NumberAnimation {
        target: root
        property: "flight"
        easing.type: Easing.OutCubic
    }
}
