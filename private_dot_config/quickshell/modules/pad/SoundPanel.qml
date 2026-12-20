import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../ui" as W

// Sound panel body: master volume, output devices, input devices and the
// per-app mixer — the old Volume tab's Input and Apps pages, restyled into
// this panel's row language (TideRow). Brightness stays in the strip.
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
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: 15
            text: "Output"
        }

        Repeater {
            model: Audio.sinks
            delegate: TideRow {
                required property var modelData
                Layout.fillWidth: true
                active: modelData.name === Audio.defaultSink
                icon: active ? "circle-check" : "volume-2"
                label: modelData.description
                sub: active ? "Active" : ""
                onClicked: Audio.setDefaultSink(modelData.name)
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

                Text {
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: 15
            text: "Input"
        }

        Repeater {
            model: Audio.sources
            delegate: TideRow {
                required property var modelData
                Layout.fillWidth: true
                active: modelData.name === Audio.defaultSource
                icon: active ? "circle-check" : "mic"
                label: modelData.description
                sub: active ? "Active" : ""
                onClicked: Audio.setDefaultSource(modelData.name)
            }
        }
    }

    // Per-application mixer. One row per app: icon, name, mute, track,
    // value. It composes W.SliderTrack directly rather than using W.Slider,
    // whose icon/track/readout arrangement has no room for the app's name
    // — the drag mechanism is shared either way.
    //
    // One LiveSetting per stream rather than writing pactl on every drag
    // pixel: it debounces and serializes the write, and — more importantly
    // — holds the value optimistically, so the handle tracks the cursor
    // instead of waiting for pactl to answer.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

                Text {
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: 15
            text: "Apps"
        }

        Repeater {
            model: Audio.streams
            delegate: Rectangle {
                id: row

                required property var modelData
                // Deliberately not called `state`: that is a built-in Item
                // property, and shadowing it here would quietly break any
                // later use of QML states on this row.
                readonly property var vol: Audio.streamState[row.modelData.index]
                    ?? ({ volume: 0, muted: false })

                Layout.fillWidth: true
                implicitHeight: 68
                radius: 8
                color: rowMa.containsMouse
                    ? Colors.alpha(Colors.tideLabel, 0.08)
                    : Colors.alpha(Colors.tideLabel, 0.04)
                Behavior on color { ColorAnimation { duration: Metrics.durationFast } }

                // Feed pactl's own reading in whenever the service
                // refreshes. LiveSetting ignores it while a write of ours
                // is still in flight, which is what stops a drag from
                // fighting the value it just sent.
                onVolChanged: level.report(row.vol.volume)
                Component.onCompleted: level.report(row.vol.volume)

                LiveSetting {
                    id: level
                    command: (v) => Audio.streamVolumeCommand(row.modelData.index, v)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 16

                    Item {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        Layout.alignment: Qt.AlignVCenter

                        IconImage {
                            anchors.fill: parent
                            visible: row.modelData.icon.length > 0
                            source: row.modelData.icon
                        }
                        W.Icon {
                            anchors.centerIn: parent
                            visible: row.modelData.icon.length === 0
                            name: "volume-2"
                            size: 26
                            color: Colors.tideSecondary
                        }
                    }

                    // Fixed rather than fillWidth, so every app's track starts
                    // at the same x however long the names are.
                    Text {
                        Layout.preferredWidth: 150
                        text: row.modelData.name
                        color: Colors.tideLabel
                        font.family: "Inter"
                        font.pixelSize: 20
                        elide: Text.ElideRight
                    }

                    W.IconButton {
                        icon: row.vol.muted ? "volume-x" : "volume-2"
                        glyphColor: row.vol.muted
                            ? Colors.alpha(Colors.tideLabel, 0.5) : Colors.tideSecondary
                        onClicked: Audio.setStreamMute(row.modelData.index, !row.vol.muted)
                    }

                    W.SliderTrack {
                        Layout.fillWidth: true
                        fraction: level.value / 100
                        onMoved: (f) => level.set(f * 100)
                        fillColor: row.vol.muted
                            ? Colors.alpha(Colors.accent, 0.3) : Colors.accent
                    }

                    Text {
                        text: Math.round(level.value) + "%"
                        color: Colors.tideLabel
                        font.family: "Inter"
                        font.pixelSize: 15
                        font.features: { "tnum": 1 }
                        Layout.preferredWidth: 41
                        horizontalAlignment: Text.AlignRight
                    }
                }

                MouseArea {
                    id: rowMa
                    // Hover tint only: NoButton lets presses fall through to
                    // the mute button and the track below.
                    acceptedButtons: Qt.NoButton
                    anchors.fill: parent
                    hoverEnabled: true
                }
            }
        }

        W.EmptyRow {
            visible: Audio.streams.length === 0
            text: "Nothing playing"
        }
    }
}
