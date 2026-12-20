import QtQuick
import QtQuick.Layouts
import "../../../config"
import "../../../services"
import "../../ui" as W

// Panel content only — the inline tab behind the overview's three ring
// gauges (click any of them, see modules/controlpane/PanelHost.qml). One page per
// ring (a PageBar switches them), in the same order, each leading with the same percentage its ring
// shows in the same escalating color (Colors.loadColor), so what you clicked
// and what you're now reading are visibly the same measurement.
//
// The fourth page, Mouse, holds the pointer sensitivity slider.
//
// Drawn in SoundPanel's row language: Inter 20 headers with the headline
// figure right, a thin bar restating it, 15px key/value rows under.
//
// Rows the machine doesn't expose hide themselves rather than showing a
// confident 0 — services/SystemStats.qml leaves anything it couldn't read at
// 0, and which sensors exist genuinely varies (this box's iGPU reports
// neither fan nor power draw, its discrete card reports both).
ColumnLayout {
    id: root
    spacing: 24

    function formatKb(kb) {
        return kb >= 1048576 ? (kb / 1048576).toFixed(1) + " GiB"
            : kb >= 1024 ? Math.round(kb / 1024) + " MiB"
            : Math.round(kb) + " KiB"
    }
    function formatBytes(b) {
        return root.formatKb(b / 1024)
    }

    // Section heading: name, the headline percentage, and a thin bar saying
    // the same thing again without needing digits parsed.
    component Header: ColumnLayout {
        property string heading: ""
        property real percent: 0
        readonly property color tint: Colors.loadColor(percent)

        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: heading
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
            }
            Text {
                text: Math.round(percent) + "%"
                color: tint
                font.family: "Inter"
                font.pixelSize: 20
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 8
            radius: Metrics.radiusTrack
            color: Colors.base
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, percent / 100))
                height: parent.height
                radius: Metrics.radiusTrack
                color: tint
                Behavior on width { NumberAnimation { duration: Metrics.durationValue; easing.type: Easing.OutCubic } }
            }
        }
    }

    // One label/value line. `visible` is left to each call site so a sensor
    // that isn't there drops out entirely, its gap included.
    component Row: RowLayout {
        property string label: ""
        property string value: ""

        Layout.fillWidth: true
        spacing: 8
        Text {
            Layout.fillWidth: true
            text: label
            color: Colors.tideSecondary
            font.family: "Inter"
            font.pixelSize: 15
            elide: Text.ElideRight
        }
        Text {
            text: value
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: 15
            font.features: { "tnum": 1 }
        }
    }

    W.PageBar { id: pages; model: ["CPU", "Memory", "GPU", "Mouse"] }

    ColumnLayout {
        visible: pages.current === 0
        Layout.fillWidth: true
        spacing: 10
        Header { heading: "CPU"; percent: SystemStats.cpuPercent }
        Row {
            label: "Clock"
            value: Math.round(SystemStats.cpuFreqMhz) + " MHz"
            visible: SystemStats.cpuFreqMhz > 0
        }
        Row {
            label: "Temperature"
            value: SystemStats.cpuTempC.toFixed(1) + " °C"
            visible: SystemStats.cpuTempC > 0
        }
        Row {
            label: "Load (1/5/15m)"
            value: SystemStats.loadAvg
            visible: SystemStats.loadAvg !== ""
        }
    }

    ColumnLayout {
        visible: pages.current === 1
        Layout.fillWidth: true
        spacing: 10
        Header { heading: "Memory"; percent: SystemStats.ramPercent }
        Row {
            label: "Used"
            value: root.formatKb(SystemStats.ramUsedKb) + " / " + root.formatKb(SystemStats.ramTotalKb)
            visible: SystemStats.ramTotalKb > 0
        }
        Row {
            label: "Available"
            value: root.formatKb(SystemStats.ramAvailableKb)
            visible: SystemStats.ramTotalKb > 0
        }
        Row {
            label: "Swap"
            value: SystemStats.swapUsedKb > 0
                ? root.formatKb(SystemStats.swapUsedKb) + " / " + root.formatKb(SystemStats.swapTotalKb)
                : "unused (" + root.formatKb(SystemStats.swapTotalKb) + ")"
            visible: SystemStats.swapTotalKb > 0
        }
    }

    ColumnLayout {
        visible: pages.current === 2
        Layout.fillWidth: true
        spacing: 10
        // The ring tracks VRAM, so that stays the headline here too; the
        // core's own busy figure is a row rather than a second competing
        // number in the heading.
        Header { heading: "GPU"; percent: SystemStats.vramPercent }
        Row {
            label: "VRAM"
            value: root.formatBytes(SystemStats.vramUsedBytes)
                + " / " + root.formatBytes(SystemStats.vramTotalBytes)
            visible: SystemStats.vramTotalBytes > 0
        }
        Row {
            label: "Temperature"
            value: SystemStats.gpuTempC.toFixed(1) + " °C"
            visible: SystemStats.gpuTempC > 0
        }
        Row {
            label: "Power draw"
            value: SystemStats.gpuPowerW.toFixed(1) + " W"
            visible: SystemStats.gpuPowerW > 0
        }
        Row {
            label: "Fan speed"
            value: Math.round(SystemStats.gpuFanRpm) + " RPM"
            visible: SystemStats.gpuFanRpm > 0
        }
    }

    ColumnLayout {
        visible: pages.current === 3
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Sensitivity"
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
            }
            Text {
                text: Mouse.sensitivity.toFixed(2)
                color: Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
                font.features: { "tnum": 1 }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            W.Icon {
                name: "mouse"
                size: 26
                color: Colors.tideSecondary
            }
            W.SliderTrack {
                Layout.fillWidth: true
                // sensitivity is -1..1 (Hyprland's own libinput accel-speed
                // range); SliderTrack is always 0..1, so the mapping lives
                // here where the reason for it is visible.
                fraction: (Mouse.sensitivity + 1) / 2
                onMoved: (f) => Mouse.setSensitivity(f * 2 - 1)
                fillColor: Colors.accent
            }
        }
    }
}
