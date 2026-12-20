pragma Singleton
import QtQuick

// Which pad panel is open, if any: bluetooth/network/volume/system/
// clipboard/media, "search", or "" for the grid. Panel-like and exclusive —
// picking a different one swaps the visible panel rather than stacking them.
// Pane animation state stays in modules/pad/Pane.qml; it never becomes a
// second source of truth for this id.
QtObject {
    id: root

    property string inlineOpen: ""

    function isInlineOpen(name) {
        return root.inlineOpen === name
    }

    function toggleInline(name) {
        root.inlineOpen = (root.inlineOpen === name) ? "" : name
    }

    function close() {
        inlineOpen = ""
    }
}
