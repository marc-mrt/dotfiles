import QtQuick
import "../../config"

// Keyboard cursor for cards that are not W.BigCard. The outer five-pixel band
// is the soft glow; the 1.5px inner ring stays distinct from hover.
Item {
    id: root

    property bool active: false
    property real radius: Metrics.tideRadiusTile

    visible: root.active
    anchors.fill: parent
    anchors.margins: -5

    Rectangle {
        anchors.fill: parent
        radius: root.radius + 5
        color: "transparent"
        border.width: 5
        border.color: Colors.alpha(Colors.accent, 0.12)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: root.radius + 1
        color: "transparent"
        border.width: 1.5
        border.color: Colors.alpha(Colors.accent, 0.9)
    }
}
