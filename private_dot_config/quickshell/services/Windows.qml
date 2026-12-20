pragma Singleton
import QtQuick
import Quickshell.Io
import "windowGroups.js" as WindowGroups

// One snapshot of Hyprland's windows and monitors, shared by the switcher
// and the Control Pane's Window list. Straight from `hyprctl -j`, not
// Quickshell's Hyprland.toplevels: its per-window lastIpcObject turned out
// stale or empty for windows without a recent IPC event, which put a real
// window on workspace 1 into a bogus "workspace 0" bucket. hyprctl is cheap
// enough to run on every SUPER+Tab press.
//
// refresh() re-queries; `refreshed` fires once both answers have landed. A
// refresh asked for while one runs is folded into one more run after it.
QtObject {
    id: root

    // Raw `hyprctl clients -j` / `monitors -j` objects.
    property var clients: []
    property var monitors: []
    // [{ wsId, windows, bounds }], see windowGroups.js.
    property var groups: []

    signal refreshed()

    property int _waiting: 0
    property bool _again: false

    function refresh() {
        if (_waiting > 0) {
            _again = true
            return
        }
        _waiting = 2
        clientsProc.running = true
        monitorsProc.running = true
    }

    function _landed() {
        if (--_waiting > 0)
            return
        groups = WindowGroups.groupByWorkspace(clients)
        if (_again) {
            _again = false
            refresh()
            return
        }
        refreshed()
    }

    function _parse(text) {
        try {
            return JSON.parse(text)
        } catch (e) {
            return []
        }
    }

    property Process clientsProc: Process {
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clients = root._parse(text)
                root._landed()
            }
        }
    }

    property Process monitorsProc: Process {
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.monitors = root._parse(text)
                root._landed()
            }
        }
    }
}
