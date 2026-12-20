import QtQuick
import QtQuick.Layouts
import "../../config"

// A one-line text field with an accent button beside it, opened inside a
// Panel row (Wi-Fi password, saved password). Enter or the button submits.
//
// The text is owned by the caller through `seed`, not by this field: a
// poll can rebuild the row's delegate at any time, and a field-owned text
// would lose what is being typed. The field shows `seed` whenever it
// changes and when it opens, and reports every keystroke through `edited`.
RowLayout {
    id: root

    property string seed: ""
    property string buttonText: ""
    property bool password: false
    // Takes keyboard focus while true; usually the same as `visible`.
    property bool active: visible

    signal edited(string text)
    signal submitted(string text)

    function show() {
        if (input.text !== root.seed)
            input.text = root.seed
    }
    onSeedChanged: show()
    onActiveChanged: if (active) show()
    Component.onCompleted: show()

    Layout.fillWidth: true
    Layout.leftMargin: 30
    Layout.rightMargin: 6
    Layout.topMargin: 2
    Layout.bottomMargin: 4
    spacing: 6

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 34
        radius: Metrics.radiusControl
        color: Colors.alpha(Colors.tideLabel, 0.06)
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            verticalAlignment: TextInput.AlignVCenter
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: 15
            echoMode: root.password ? TextInput.Password : TextInput.Normal
            clip: true
            focus: root.active
            onTextEdited: root.edited(text)
            onAccepted: root.submitted(text)
        }
    }
    Rectangle {
        implicitWidth: 70
        implicitHeight: 34
        radius: Metrics.radiusControl
        // Lightened rather than tinted: a faint overlay is invisible on an
        // accent-filled button.
        color: buttonMa.containsMouse ? Qt.lighter(Colors.accent, 1.2) : Colors.accent
        Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
        Text {
            anchors.centerIn: parent
            text: root.buttonText
            color: Colors.tideFillTop
            font.family: "Inter"
            font.pixelSize: 15
        }
        MouseArea {
            id: buttonMa
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.submitted(input.text)
        }
    }
}
