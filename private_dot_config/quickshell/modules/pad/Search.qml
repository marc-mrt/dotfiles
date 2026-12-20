import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../ui" as W
import "searchScore.js" as Score

// Unified search — apps, open windows, and pad shortcuts in one filtered,
// keyboard-navigable list. Pad.qml forwards Up/Down/Enter from its hidden
// key-catcher into moveSelection()/activateSelected() below; query text
// itself is owned by PadState.searchQuery (Pad.qml writes it as you type).
ColumnLayout {
    id: root
    spacing: 8

    // Raw (trimmed) text: the scorer lowercases for itself, and the run
    // fallback and calculator need what was actually typed.
    readonly property string query: PadState.searchQuery.trim()

    // Only panels that exist in the Tide pad are searchable destinations.
    readonly property var shortcuts: [
        { id: "network", name: "Network", target: "network" },
        { id: "bluetooth", name: "Bluetooth", target: "bluetooth" },
        { id: "volume", name: "Sound", target: "volume", keywords: ["volume", "audio"] },
        { id: "system", name: "System", target: "system" },
        { id: "media", name: "Media", target: "media" },
        { id: "clipboard", name: "Clipboard", target: "clipboard" }
    ]

    // Session actions are results only while you are searching for them —
    // never on an empty query, where one stray Enter must not offer a
    // reboot. `verb` is non-empty for the ones that ask for a second Enter.
    readonly property var sessionEntries: [
        { id: "lock", name: "Lock", icon: "lock", verb: "", keywords: ["screen"] },
        { id: "suspend", name: "Suspend", icon: "moon", verb: "", keywords: ["sleep"] },
        { id: "logout", name: "Log out", icon: "log-out", verb: "log out", keywords: ["logout", "sign out", "exit"] },
        { id: "reboot", name: "Reboot", icon: "rotate-ccw", verb: "reboot", keywords: ["restart"] },
        { id: "poweroff", name: "Power off", icon: "power", verb: "power off", keywords: ["shutdown", "shut down"] }
    ]

    // The item lists below are built once per source change, not per
    // keystroke: they must never read root.query, or every character would
    // re-run Hypr.iconForClass / Quickshell.iconPath for every entry. Only
    // the cheap Score.rank() call depends on the query.

    // Window match is on title OR class, so "firefox" finds a window whose
    // title is the page name.
    readonly property var windowItems: Hyprland.toplevels.values.map(t => {
        const cls = (t.lastIpcObject && t.lastIpcObject.class) || ""
        return {
            id: t.address, kind: "window", toplevel: t,
            name: t.title || cls || "Window", alt: cls,
            iconPath: Hypr.iconForClass(cls)
        }
    })
    readonly property var windowResults: Score.rank(root.windowItems, root.query, {}, 5)

    readonly property var appItems: DesktopEntries.applications.values
        .filter(e => !e.noDisplay)
        .map(e => ({
            id: e.id, kind: "app", entry: e, name: e.name,
            generic: e.genericName ? e.genericName : "",
            keywords: e.keywords ? e.keywords : [],
            iconPath: Quickshell.iconPath(e.icon, "")
        }))
    // Counts are read here so a launch re-ranks the next search.
    readonly property var appResults: Score.rank(root.appItems, root.query, LaunchHistory.counts, 8)

    readonly property var shortcutResults: Score.rank(
        root.shortcuts.map(s => ({ id: s.id, kind: "panel", name: s.name, iconPath: "",
                                   target: s.target, keywords: s.keywords || [] })),
        root.query, {}, 0)

    readonly property var sessionResults: root.query === "" ? []
        : Score.rank(root.sessionEntries.map(s => Object.assign({ kind: "session", iconPath: "" }, s)),
                     root.query, {}, 0)

    // "= 14" on top; Enter copies. Null for anything that isn't arithmetic.
    readonly property var calcValue: Score.calc(root.query)
    readonly property var calcResults: root.calcValue === null ? []
        : [{ kind: "calc", name: "= " + String(+root.calcValue.toPrecision(12)),
             value: String(+root.calcValue.toPrecision(12)), iconPath: "" }]

    // Apps lead, matching the old drun muscle memory — window switching has
    // its own dedicated SUPER+Tab overlay now (modules/WindowSwitcher.qml),
    // so this list no longer needs a windows-first bias.
    // ...except a tab named outright (Score.isTabPrefix), which leads.
    readonly property var matches: [...calcResults,
        ...shortcutResults.filter(r => Score.isTabPrefix(root.query, r.name)),
        ...appResults, ...windowResults,
        ...shortcutResults.filter(r => !Score.isTabPrefix(root.query, r.name)),
        ...sessionResults]

    // Nothing matched: offer to run what was typed instead of a dead end.
    readonly property var results: (matches.length === 0 && root.query !== "")
        ? [{ kind: "run", name: "Run '" + root.query + "'", iconPath: "" }]
        : matches

    property int selected: 0
    // Reset on a new query only. Live window titles change `results` while
    // you arrow through it; snapping to 0 then made the highlight jump.
    onQueryChanged: { selected = 0; armed = "" }
    onResultsChanged: selected = Math.max(0, Math.min(selected, results.length - 1))

    // Id of the session entry waiting for its confirming second Enter.
    property string armed: ""
    Timer {
        id: armTimer
        interval: 3000
        onTriggered: root.armed = ""
    }

    // Copying needs wl-copy; without it the calculator row just shows.
    property bool canCopy: false
    Process {
        running: true
        command: ["sh", "-c", "command -v wl-copy"]
        onExited: code => root.canCopy = code === 0
    }

    // Where the current selection sits within this list, in this item's own
    // coordinates. Published so whatever is scrolling us can keep it in
    // view — the pane's body scroll clips this list (r3-V3b: the pane is
    // the only host), and Up/Down would otherwise happily walk the
    // selection straight off the bottom of the visible area with nothing
    // appearing to happen.
    property real selectionY: 0
    property real selectionHeight: 0

    // Keep the selection inside whatever Flickable hosts this list.
    function revealSelection() {
        let p = parent
        while (p && p.contentY === undefined)
            p = p.parent
        if (!p || !p.interactive)
            return
        // The pane morphs in from the source tile with a body only a few
        // px tall; a reveal during that flight pins contentY to the tiny
        // viewport and scrolls the field row out of view for good (r4 —
        // the search card opened showing results but no field). Skip
        // while the flight runs; the settled view keeps row 0 visible
        // anyway, and later selection moves re-run this.
        let paneItem = p.parent
        while (paneItem && paneItem.busy === undefined)
            paneItem = paneItem.parent
        if (paneItem && paneItem.busy)
            return
        if (selectionY < p.contentY)
            p.contentY = selectionY
        else if (selectionY + selectionHeight > p.contentY + p.height)
            p.contentY = selectionY + selectionHeight - p.height
    }
    onSelectionYChanged: revealSelection()
    onSelectionHeightChanged: revealSelection()

    function moveSelection(delta) {
        if (root.results.length === 0)
            return
        root.armed = ""
        root.selected = (root.selected + delta + root.results.length) % root.results.length
    }

    function activateSelected() {
        activate(root.selected)
    }

    function activate(index) {
        const r = root.results[index]
        if (!r)
            return
        // Apps/windows hand off to another window entirely, so get out of
        // the way. Panels stay in the pad and morph from their grid card.
        if (r.kind === "app") {
            LaunchHistory.bump(r.id)
            r.entry.execute()
            PadState.close()
        } else if (r.kind === "window") {
            Hypr.focusWindow(r.toplevel.address)
            PadState.close()
        } else if (r.kind === "panel") {
            // Leaves the query/PadState cleanup to Pad.qml's reactive
            // handler (fires off inlineOpen leaving "search") — no direct
            // call here, same as clicking a widget tile wouldn't need one.
            PanelState.inlineOpen = r.target
        } else if (r.kind === "session") {
            // Destructive ones need Enter twice within 3s; the row text
            // says so (see label below). Lock/suspend are harmless.
            if (r.verb !== "" && root.armed !== r.id) {
                root.armed = r.id
                armTimer.restart()
                return
            }
            armTimer.stop()
            root.armed = ""
            Session[r.id]()
            PadState.close()
        } else if (r.kind === "calc") {
            if (!root.canCopy)
                return
            Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", r.value])
            PadState.close()
        } else if (r.kind === "run") {
            // sh -c so pipes and args work like a terminal line; from $HOME
            // because the shell's own cwd is meaningless to the user.
            Quickshell.execDetached({ command: ["sh", "-c", root.query],
                                      workingDirectory: Quickshell.env("HOME") })
            PadState.close()
        }
    }

    // Search field — display only, the hidden TextInput in Pad.qml is what
    // actually owns keyboard focus and writes PadState.searchQuery.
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
            visible: PadState.searchQuery !== ""
            Layout.maximumWidth: root.width - 60
            text: PadState.searchQuery
            color: Colors.text
            font.pixelSize: Metrics.fontBody
            elide: Text.ElideRight
        }
        // The hidden TextInput owns the real cursor; this one just shows
        // where typing lands, blinking like a normal field. Blink through
        // opacity, never `visible`: a RowLayout drops an invisible child
        // and reflows, which slid the placeholder 10px on every blink
        // (r4). Opacity leaves the row's geometry frozen.
        Rectangle {
            id: cursor
            Layout.preferredWidth: 2
            Layout.preferredHeight: Metrics.fontBody + 2
            color: Colors.accent
            property bool on: true
            opacity: on ? 1 : 0
            Timer {
                interval: 500
                running: PadState.shown
                repeat: true
                onRunningChanged: if (running) cursor.on = true
                onTriggered: cursor.on = !cursor.on
            }
        }
        Text {
            visible: PadState.searchQuery === ""
            Layout.fillWidth: true
            text: "Type to search apps, windows, settings\u2026"
            color: Colors.alpha(Colors.text, 0.4)
            font.pixelSize: Metrics.fontBody
            elide: Text.ElideRight
        }
        Item { Layout.fillWidth: PadState.searchQuery !== "" }
    }

    Repeater {
        model: root.results
        delegate: W.ListRow {
            id: row
            required property var modelData
            required property int index

            selected: row.index === root.selected
            // A real app/window icon when one resolves; a generic glyph
            // (never blank) for pad shortcuts or when lookup fails.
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
            status: row.modelData.kind === "calc" && root.canCopy ? "Enter to copy" : ""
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
