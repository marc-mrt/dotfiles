import QtQuick
import "../../config"
import "../../services"

// CPU / RAM / VRAM readout, top-right of the System tile: label + value over
// a 40x3 bar; past the load threshold the value and bar use Colors.loadColor
// (the same escalation the old gauges used). Display-only.
Column {
    id: root
    spacing: 8

    component Stat: Column {
        id: stat
        property string label
        property real pct: 0
        // Value override for non-percent rows (e.g. "45 °C"); empty = "NN%".
        property string value: ""
        property bool bar: true
        readonly property bool warn: bar && pct >= 60
        readonly property color tint: warn ? Colors.loadColor(pct) : Colors.accent
        spacing: 3
        anchors.right: parent.right
        Row {
            anchors.right: parent.right
            spacing: 8
            Text {
                text: stat.label
                color: Colors.tideSecondary
                font.family: "Inter"
                font.pixelSize: Metrics.tideLabelSmall
                anchors.baseline: val.baseline
            }
            Text {
                id: val
                text: stat.value !== "" ? stat.value : Math.round(stat.pct) + "%"
                color: stat.warn ? stat.tint : Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: Metrics.tideStateLine
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            visible: stat.bar
            anchors.right: parent.right
            width: 40; height: 3; radius: 1.5
            color: Colors.alpha(Colors.tideLabel, 0.10)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, stat.pct / 100))
                height: 3; radius: 1.5
                color: stat.tint
            }
        }
    }

    Stat { label: "CPU"; pct: SystemStats.cpuPercent }
    Stat { label: "RAM"; pct: SystemStats.ramPercent }
    Stat { label: "VRAM"; pct: SystemStats.vramPercent }
    // r4 (Marc): temperature row under the readout, no bar; hidden when the
    // sensor reads nothing (same guard the System panel's temp row uses).
    Stat {
        label: "TEMP"
        value: Math.round(SystemStats.cpuTempC) + " °C"
        bar: false
        visible: SystemStats.cpuTempC > 0
    }
}
