import QtQuick
import "../../config"

// One Tide grid tile: icon top-left, label (and optional state line) bottom-left,
// an optional content slot (children land over the whole tile). Hover and
// keyboard-focus looks are separate on purpose: hover strengthens fill and
// border, focus adds an accent ring with a soft glow.
Card {
    id: root

    property string icon: ""
    property string label: ""
    property string stateText: ""
    // Keyboard cursor is on this tile (set by the pad's grid walk).
    property bool focused: false
    default property alias content: slot.data
    signal clicked

    tide: true
    hot: ma.containsMouse || ma.pressed

    Item { id: slot; anchors.fill: parent }

    Icon {
        x: Metrics.tideTilePadding
        y: Metrics.tideTilePadding
        name: root.icon
        size: Metrics.tideTileIcon
        color: Colors.accent
    }

    Column {
        x: Metrics.tideTilePadding
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.tideTilePadding
        width: parent.width - 2 * Metrics.tideTilePadding
        spacing: 4

        Text {
            text: root.label
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: Metrics.tideLabelBig
        }
        Text {
            visible: root.stateText !== ""
            text: root.stateText
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: Metrics.tideStateLine
            elide: Text.ElideRight
            width: parent.width
        }
    }

    // Focus ring + glow, drawn outside the border so it never shifts content.
    Rectangle {
        visible: root.focused
        anchors.fill: parent
        anchors.margins: -5
        radius: root.radius + 5
        color: "transparent"
        border.width: 5
        border.color: Colors.alpha(Colors.accent, 0.12)
    }
    Rectangle {
        visible: root.focused
        anchors.fill: parent
        anchors.margins: -1
        radius: root.radius + 1
        color: "transparent"
        border.width: 1.5
        border.color: Colors.alpha(Colors.accent, 0.9)
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
