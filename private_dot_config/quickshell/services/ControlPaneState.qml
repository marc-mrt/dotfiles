pragma Singleton
import QtQuick

// What the Control Pane shows: whether it is up, which Panel is open, and
// the search query. One exclusive view at a time — `panel` is "" for the
// Grid, a Panel id ("bluetooth", "network", "sound", "system", "clipboard",
// "media", "games") or "search". Opening another Panel swaps it rather
// than stacking. PanelHost's morph state never becomes a second source of
// truth for this id.
QtObject {
    id: root

    // Every Panel by id; Search offers them by name and keywords.
    readonly property var panels: [
        { id: "bluetooth", name: "Bluetooth" },
        { id: "network", name: "Network" },
        { id: "sound", name: "Sound", keywords: ["volume", "audio"] },
        { id: "system", name: "System" },
        { id: "clipboard", name: "Clipboard" },
        { id: "media", name: "Media" },
        { id: "games", name: "Games", keywords: ["lutris", "library"] }
    ]

    property bool shown: false
    property string panel: ""
    property string query: ""

    // Leaving Search drops its query, so typing later starts fresh.
    onPanelChanged: {
        if (panel !== "search")
            query = ""
    }

    // Show the Control Pane on `view` ("" = the Grid).
    function open(view) {
        if (!shown) {
            query = ""
            shown = true
        }
        panel = view || ""
    }

    // No view: close if shown, else open on the Grid. With a view: close
    // when already showing it, else open on it.
    function toggle(view) {
        if (shown && (!view || panel === view))
            close()
        else
            open(view)
    }

    // The query is left alone: the card is still fading out with the
    // results on it. ControlPane.reset() clears it once that is over.
    function close() {
        shown = false
    }

    function togglePanel(id) {
        panel = panel === id ? "" : id
    }

    function closePanel() {
        panel = ""
    }
}
