import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../services"

// App icon + title along the bottom of a window copy, as the switcher and
// the Window list draw it. Hides itself when the copy is too short to read
// it. `client` is a raw `hyprctl clients -j` object.
Rectangle {
    id: root

    required property var client

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: Metrics.switcherFooterHeight
    visible: parent.height > height * 1.5
    color: Qt.rgba(0, 0, 0, 0.55)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 6

        IconImage {
            Layout.preferredWidth: 19
            Layout.preferredHeight: 19
            source: Hypr.iconForClass(root.client.class || "")
        }
        Text {
            Layout.fillWidth: true
            text: root.client.title || "Window"
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: Metrics.tideLabelSmall
            elide: Text.ElideRight
        }
    }
}
