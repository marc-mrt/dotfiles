import QtQuick
import QtQuick.Layouts
import "../../config"

// Segmented control that switches between the pages inside one tab (see
// CONTEXT.md: a tab is the Control Pane slot, a page is a body within it). Give it
// `model` (page titles); `current` is the selected index, starting at 0 and
// changed only by clicking a segment, so a tab that recreates its body
// reopens on the first page. It sits at the top of the Section that also
// holds its pages.
//
// Each segment is drawn in the panel's row language (modules/controlpane/panels/TideRow):
// 68px tall, radius 8, the row fills, and the selected page tints accent
// with its border and accent text. With the keyboard cursor (selected)
// every segment takes the border in full accent, so the focused control
// stays visible the way the old bar outline did.
Item {
    id: root
    property var model: []
    property int current: 0

    // Keyboard cursor (modules/controlpane/PanelHost.qml): Left/Right step the page.
    property bool selected: false
    function nudge(delta) {
        root.current = Math.max(0, Math.min(root.model.length - 1, root.current + delta))
    }

    Layout.fillWidth: true
    implicitHeight: 68

    Row {
        anchors.fill: parent
        spacing: 10
        Repeater {
            model: root.model
            delegate: Rectangle {
                id: seg
                required property int index
                required property string modelData
                readonly property bool active: index === root.current

                width: (root.width - 10 * (root.model.length - 1)) / root.model.length
                height: parent.height
                radius: 8
                color: seg.active ? Colors.alpha(Colors.accent, 0.14)
                    : segMa.containsMouse ? Colors.alpha(Colors.tideLabel, 0.08)
                    : Colors.alpha(Colors.tideLabel, 0.04)
                border.width: seg.active || root.selected ? 1 : 0
                border.color: root.selected ? Colors.accent : Colors.alpha(Colors.accent, 0.45)
                Behavior on color { ColorAnimation { duration: Metrics.durationFast } }

                Text {
                    anchors.centerIn: parent
                    text: seg.modelData
                    color: seg.active ? Colors.accent : Colors.tideLabel
                    font.family: "Inter"
                    font.pixelSize: 20
                    Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
                }

                MouseArea {
                    id: segMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.current = seg.index
                }
            }
        }
    }
}
