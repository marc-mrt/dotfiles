import QtQuick
import "../../config"

// One big card in the Grid: icon top-left, label (and optional state line) bottom-left,
// an optional content slot (children land over the whole card). Hover and
// keyboard-focus looks are separate on purpose: hover strengthens fill and
// border, focus adds an accent ring with a soft glow.
Card {
    id: root

    property string icon: ""
    property string label: ""
    property string stateText: ""
    // Thin bar under the state line (0..1); -1 = none. The row is always
    // reserved so every big card's state line sits on the same baseline.
    property real barValue: -1
    // Keyboard cursor is on this card (set by the Control Pane's grid walk).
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
        // Hover/activation turns the icon white, not accent.
        color: root.hot ? Colors.tideLabel : Colors.accent
        Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
    }

    Column {
        x: Metrics.tideTilePadding
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.tideTilePadding
        width: parent.width - 2 * Metrics.tideTilePadding
        spacing: 4

        Text {
            id: labelText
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
            font.features: { "tnum": 1 }
        }
        Item {
            width: labelText.implicitWidth
            height: 4
            Rectangle {
                visible: root.barValue >= 0
                anchors.fill: parent
                radius: 2
                color: Colors.alpha(Colors.tideLabel, 0.14)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, root.barValue))
                    height: 4
                    radius: 2
                    color: Colors.accent
                }
            }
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
