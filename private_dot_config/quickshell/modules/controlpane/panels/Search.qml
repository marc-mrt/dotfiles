import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../../config"
import "../../../services"
import "../../ui" as W
import "../armMachine.js" as ArmMachine

// Search — SearchIndex's results for the query as one keyboard-navigable
// list. ControlPane.qml forwards Up/Down/Enter from its hidden
// key-catcher into moveSelection()/activateSelected() below; query text
// itself is owned by ControlPaneState.query (ControlPane.qml writes it as you type).
ColumnLayout {
    id: root
    spacing: 8

    // Raw (trimmed) text: the scorer lowercases for itself, and the run
    // fallback and calculator need what was actually typed.
    readonly property string query: ControlPaneState.query.trim()

    readonly property var results: SearchIndex.results(root.query)

    property int selected: 0
    // Reset on a new query only. Live window titles change `results` while
    // you arrow through it; snapping to 0 then made the highlight jump.
    onQueryChanged: { selected = 0; disarm() }
    onResultsChanged: selected = Math.max(0, Math.min(selected, results.length - 1))

    // Destructive session entries need Enter twice within
    // ArmMachine.CONFIRM_MS, as on the Rail; `armed` drives the row text.
    property var armState: ArmMachine.create()
    readonly property string armed: armState.armed
    function disarm() {
        armTimer.stop()
        armState = ArmMachine.create()
    }
    Timer {
        id: armTimer
        interval: ArmMachine.CONFIRM_MS
        onTriggered: root.disarm()
    }

    // Where the current selection sits, in this item's coordinates.
    // PanelHost reads these to keep the selection scrolled into view.
    property real selectionY: 0
    property real selectionHeight: 0

    function moveSelection(delta) {
        if (root.results.length === 0)
            return
        root.disarm()
        root.selected = (root.selected + delta + root.results.length) % root.results.length
    }

    function activateSelected() {
        activate(root.selected)
    }

    // Left/Right belong to the query text, not to the results.
    function nudge(delta) {
        return false
    }

    function activate(index) {
        const r = root.results[index]
        if (!r)
            return
        // Apps/windows hand off to another window entirely, so get out of
        // the way. Panels stay in the Control Pane and morph from their grid card.
        if (r.kind === "app") {
            LaunchHistory.bump(r.id)
            r.entry.execute()
            ControlPaneState.close()
        } else if (r.kind === "window") {
            Hypr.focusWindow(r.toplevel.address)
            ControlPaneState.close()
        } else if (r.kind === "panel") {
            // Leaving "search" clears the query inside ControlPaneState.
            ControlPaneState.panel = r.target
        } else if (r.kind === "session") {
            // Lock/suspend are harmless and run at once; the row text
            // asks for the second Enter (see label below).
            const step = ArmMachine.click(root.armState, r.id, r.verb !== "", Date.now())
            root.armState = step.state
            if (step.effect === "") {
                armTimer.restart()
                return
            }
            root.disarm()
            Session[step.effect]()
            ControlPaneState.close()
        } else if (r.kind === "calc") {
            if (!SearchIndex.canCopy)
                return
            Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", r.value])
            ControlPaneState.close()
        } else if (r.kind === "run") {
            // sh -c so pipes and args work like a terminal line; from $HOME
            // because the shell's own cwd is meaningless to the user.
            Quickshell.execDetached({ command: ["sh", "-c", root.query],
                                      workingDirectory: Quickshell.env("HOME") })
            ControlPaneState.close()
        }
    }

    // Search field — display only, the hidden TextInput in ControlPane.qml is what
    // actually owns keyboard focus and writes ControlPaneState.query.
    RowLayout {
        id: w3field
        Layout.fillWidth: true
        spacing: 8
        W.Icon {
            name: "search"
            color: Colors.alpha(Colors.text, 0.5)
            size: Metrics.fontBody
        }
        Text {
            visible: ControlPaneState.query !== ""
            Layout.maximumWidth: root.width - 60
            text: ControlPaneState.query
            color: Colors.text
            font.pixelSize: Metrics.fontBody
            elide: Text.ElideRight
        }
        // The hidden TextInput owns the real cursor; this one just shows
        // where typing lands, blinking like a normal field. Blink through
        // opacity, never `visible`: a RowLayout drops an invisible child
        // and reflows, which slid the placeholder 10px on every blink
        //. Opacity leaves the row's geometry frozen.
        Rectangle {
            id: cursor
            Layout.preferredWidth: 2
            Layout.preferredHeight: Metrics.fontBody + 2
            color: Colors.accent
            property bool on: true
            opacity: on ? 1 : 0
            Timer {
                interval: 500
                running: ControlPaneState.shown
                repeat: true
                onRunningChanged: if (running) cursor.on = true
                onTriggered: cursor.on = !cursor.on
            }
        }
        Text {
            visible: ControlPaneState.query === ""
            Layout.fillWidth: true
            text: "Type to search apps, windows, settings\u2026"
            color: Colors.alpha(Colors.text, 0.4)
            font.pixelSize: Metrics.fontBody
            elide: Text.ElideRight
        }
        Item { Layout.fillWidth: ControlPaneState.query !== "" }
    }

    Repeater {
        model: root.results
        delegate: W.ListRow {
            id: row
            required property var modelData
            required property int index

            selected: row.index === root.selected
            // A real app/window icon when one resolves; a generic glyph
            // (never blank) for Control Pane shortcuts or when lookup fails.
            iconSource: row.modelData.iconPath
            icon: row.modelData.kind === "app" ? "app-window"
                : row.modelData.kind === "window" ? "panels-top-left"
                : row.modelData.kind === "session" ? row.modelData.icon
                : row.modelData.kind === "calc" ? "calculator"
                : row.modelData.kind === "run" ? "terminal"
                : "settings"
            glyphColor: Colors.alpha(Colors.text, 0.6)
            // Armed session rows become the confirmation prompt, in the
            // same destructive red as ListRow's action preview.
            readonly property bool armed: row.modelData.kind === "session"
                && root.armed === row.modelData.id
            label: row.armed ? "Press Enter again to " + row.modelData.verb : row.modelData.name
            labelColor: row.armed ? Colors.destructive : Colors.text
            status: row.modelData.kind === "calc" && SearchIndex.canCopy ? "Enter to copy" : ""
            onClicked: root.activate(row.index)

            // y is only final once the layout has run, so report on both
            // "I became the selection" and "I moved".
            function reportIfSelected() {
                if (!row.selected)
                    return
                root.selectionY = row.y
                root.selectionHeight = row.height
            }
            onSelectedChanged: row.reportIfSelected()
            onYChanged: row.reportIfSelected()
            Component.onCompleted: row.reportIfSelected()
        }
    }
}
