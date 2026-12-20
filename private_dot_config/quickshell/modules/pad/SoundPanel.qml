import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"
import "../ui" as W

// Sound panel body: master volume and output devices only. Brightness stays
// in the strip; the old Volume tab's Input and Apps pages are not part of it.
ColumnLayout {
    id: root

    spacing: 24
    Component.onCompleted: Audio.refresh()

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Volume"
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
            }
            Text {
                text: Audio.volume + "%"
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
                font.features: { "tnum": 1 }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            W.IconButton {
                icon: Audio.muted ? "volume-x" : "volume-2"
                glyphColor: Audio.muted ? Colors.alpha(Colors.tideLabel, 0.5) : Colors.accent
                onClicked: Audio.toggleMute()
            }
            W.SliderTrack {
                Layout.fillWidth: true
                fraction: Audio.volume / 100
                fillColor: Audio.muted ? Colors.alpha(Colors.accent, 0.3) : Colors.accent
                onMoved: (f) => Audio.setVolume(f * 100)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: "Output"
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: 15
        }

        Repeater {
            model: Audio.sinks
            delegate: Rectangle {
                id: row

                required property var modelData
                property bool selected: false
                readonly property bool active: modelData.name === Audio.defaultSink
                signal clicked

                Layout.fillWidth: true
                Layout.preferredHeight: 68
                radius: 8
                color: active ? Colors.alpha(Colors.accent, 0.14)
                    : (selected || rowMa.containsMouse)
                    ? Colors.alpha(Colors.tideLabel, 0.08)
                    : Colors.alpha(Colors.tideLabel, 0.04)
                border.width: active ? 1 : 0
                border.color: Colors.alpha(Colors.accent, 0.45)
                onClicked: Audio.setDefaultSink(modelData.name)

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 16

                    W.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: row.active ? "circle-check" : "volume-2"
                        size: 26
                        color: row.active ? Colors.accent : Colors.tideSecondary
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: row.modelData.description
                            color: row.active ? Colors.accent : Colors.tideLabel
                            font.family: "Inter"
                            font.pixelSize: 20
                        }
                        Text {
                            visible: row.active
                            text: "Active"
                            color: Colors.tideSecondary
                            font.family: "Inter"
                            font.pixelSize: 15
                        }
                    }
                }

                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.clicked()
                }
            }
        }
    }
}
