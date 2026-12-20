import QtQuick
import QtQuick.Layouts
import "../../config"

// A Panel's header row, in Sound's "Volume … 50%" shape: title on the left,
// the controls given as children on the right.
RowLayout {
    id: root

    required property string title

    Layout.fillWidth: true
    spacing: 12

    Text {
        Layout.fillWidth: true
        text: root.title
        color: Colors.tideLabel
        font.family: "Inter"
        font.pixelSize: 20
    }
}
