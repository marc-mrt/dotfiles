pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    property var palette: ({})

    readonly property color base: palette.base ?? "#1a1b26"
    readonly property color surface: palette.surface ?? "#24283b"
    readonly property color text: palette.text ?? "#c0caf5"
    // r2 Control Pane decision (Marc, 2026-12-20): carbonfox blue accent. Overrides
    // the scheme's teal; revisit if the generated scheme itself moves.
    readonly property color accent: "#78a9ff"
    // Same red loadColor() escalates to under real pressure — shared here
    // under a semantic name for anything destructive (disconnect, forget,
    // remove) rather than load-related.
    readonly property color destructive: palette.destructive ?? "#f7768e"

    // Card look (modules/ui/Card.qml `tide`): black at ~70% alpha so the
    // compositor blur shows through the fill — r3 decision (Marc, 2026-12-20),
    // reversing r2's opaque fill. Hot is slightly lighter (lower alpha), the
    // same lift idea as r2's #0a0a0a. Amber is unchanged.
    readonly property color tideLabel: "#f2f4f8"
    readonly property color tideSecondary: "#8b949e"
    readonly property color tideAmber: "#e0a458"
    readonly property color tideFillTop: "#b3000000"     // black @ 0.70
    readonly property color tideFillBottom: "#b3000000"
    readonly property color tideFillTopHot: "#9e000000"  // black @ 0.62
    readonly property color tideFillBottomHot: "#9e000000"

    function alpha(color, a) {
        return Qt.rgba(color.r, color.g, color.b, a)
    }

    // Escalating tint for a 0-100 load figure, so a hot metric stands out at
    // a glance rather than only on close reading of the number. Shared by
    // the overview's ring gauges and the system detail tab behind them, which
    // have to agree — the same CPU reading turning amber in one and accent in
    // the other would read as two different measurements.
    function loadColor(percent) {
        return percent >= 85 ? destructive // red — under real pressure
            : percent >= 60 ? "#e0af68"  // amber — worth a glance
            : accent
    }

    property FileView view: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/generated/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            palette = JSON.parse(text())
        }
    }
}
