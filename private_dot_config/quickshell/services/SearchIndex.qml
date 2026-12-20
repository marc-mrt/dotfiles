pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "searchScore.js" as Score

// What Search can find, ranked for a query: apps, open windows, Control
// Pane Panels, session actions, a calculator line and a "run" fallback.
// A singleton so the expensive part — every desktop entry's icon lookup —
// survives the Search panel, which PanelHost recreates on every open.
//
// Item lists rebuild only when their source changes; only the cheap
// Score.rank() reads the query. results(query) is the whole interface.
QtObject {
    id: root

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

    readonly property var panelItems: ControlPaneState.panels.map(p => ({
        id: p.id, kind: "panel", name: p.name, iconPath: "", target: p.id,
        keywords: p.keywords || []
    }))

    readonly property var sessionItems: root.sessionEntries.map(
        s => Object.assign({ kind: "session", iconPath: "" }, s))

    readonly property var appItems: DesktopEntries.applications.values
        .filter(e => !e.noDisplay)
        .map(e => ({
            id: e.id, kind: "app", entry: e, name: e.name,
            generic: e.genericName ? e.genericName : "",
            keywords: e.keywords ? e.keywords : [],
            iconPath: Quickshell.iconPath(e.icon, "")
        }))

    // Window match is on title OR class, so "firefox" finds a window whose
    // title is the page name. Titles change all the time, so icons are
    // cached per class rather than looked up on every rebuild.
    property var _iconByClass: ({})
    function _classIcon(cls) {
        if (!(cls in _iconByClass))
            _iconByClass[cls] = Hypr.iconForClass(cls)
        return _iconByClass[cls]
    }
    readonly property var windowItems: Hyprland.toplevels.values.map(t => {
        const cls = (t.lastIpcObject && t.lastIpcObject.class) || ""
        return {
            id: t.address, kind: "window", toplevel: t,
            name: t.title || cls || "Window", alt: cls,
            iconPath: root._classIcon(cls)
        }
    })

    // Copying a calculator result needs wl-copy; checked once.
    property bool canCopy: false
    property Process copyCheck: Process {
        running: true
        command: ["sh", "-c", "command -v wl-copy"]
        onExited: code => root.canCopy = code === 0
    }

    // Raw (trimmed) query text: the scorer lowercases for itself, and the
    // run fallback and calculator need what was actually typed.
    function results(query) {
        const calc = Score.calc(query)
        const calcRows = calc === null ? [] : [{
            kind: "calc", name: "= " + String(+calc.toPrecision(12)),
            value: String(+calc.toPrecision(12)), iconPath: ""
        }]
        const panels = Score.rank(root.panelItems, query, {}, 0)
        // Apps lead, matching drun muscle memory (window switching has its
        // own SUPER+Tab overlay) — except a Panel named outright, which
        // leads. Counts are read here so a launch re-ranks the next search.
        const matches = [...calcRows,
            ...panels.filter(r => Score.isTabPrefix(query, r.name)),
            ...Score.rank(root.appItems, query, LaunchHistory.counts, 8),
            ...Score.rank(root.windowItems, query, {}, 5),
            ...panels.filter(r => !Score.isTabPrefix(query, r.name)),
            ...(query === "" ? [] : Score.rank(root.sessionItems, query, {}, 0))]
        // Nothing matched: offer to run what was typed instead of a dead end.
        if (matches.length === 0 && query !== "")
            return [{ kind: "run", name: "Run '" + query + "'", iconPath: "" }]
        return matches
    }
}
