pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    property var palette: ({})

    readonly property color base: palette.base ?? "#1a1b26"
    readonly property color surface: palette.surface ?? "#24283b"
    readonly property color text: palette.text ?? "#c0caf5"
    readonly property color accent: palette.accent ?? "#7aa2f7"
    // Same red loadColor() escalates to under real pressure — shared here
    // under a semantic name for anything destructive (disconnect, forget,
    // remove) rather than load-related.
    readonly property color destructive: palette.destructive ?? "#f7768e"

    // Tide look (modules/ui/Card.qml `tide`). Only the spec's named literals
    // the scheme has no role for: label / secondary text, amber, and the
    // blue-black glass gradient stops. Accent, borders and tints derive
    // from the scheme's accent at the call sites.
    readonly property color tideLabel: "#e6f1f3"
    readonly property color tideSecondary: "#8fb3b8"
    readonly property color tideAmber: "#e0a458"
    readonly property color tideFillTop: Qt.rgba(24 / 255, 40 / 255, 54 / 255, 0.80)
    readonly property color tideFillBottom: Qt.rgba(10 / 255, 18 / 255, 26 / 255, 0.82)
    readonly property color tideFillTopHot: Qt.rgba(30 / 255, 50 / 255, 66 / 255, 0.86)
    readonly property color tideFillBottomHot: Qt.rgba(14 / 255, 24 / 255, 34 / 255, 0.88)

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
