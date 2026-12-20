import QtQuick
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import "../../config"
import "../ui" as W

// Tide tray: the existing SNI actions in small circles, with one shared menu.
Row {
    id: root

    spacing: 10
    readonly property var trayCircles: {
        const circles = []
        for (let i = 0; i < trayRepeater.count; ++i)
            circles.push(trayRepeater.itemAt(i))
        return circles
    }

    Repeater {
        id: trayRepeater
        model: SystemTray.items

        // The tray restyled to the Control Pane's own look — a Card gives the
        // tide fill (black @ ~0.70), the shared border tokens and the card
        // radius (Metrics.tideRadiusTile) for free.
        W.Card {
            id: circle
            required property var modelData
            width: 36
            height: 36
            tide: true
            hot: ma.containsMouse

            IconImage {
                anchors.centerIn: parent
                source: circle.modelData.icon
                implicitSize: 22
                opacity: ma.containsMouse ? 1.0 : 0.8
                Behavior on opacity { NumberAnimation { duration: Metrics.durationFast } }
            }

            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton)
                        circle.modelData.activate()
                    else if (circle.modelData.hasMenu) {
                        trayMenu.anchorItem = circle
                        trayMenu.menu = circle.modelData.menu
                        trayMenu.visible = true
                    } else {
                        circle.modelData.display(null, 0, 0)
                    }
                }
            }

            W.ToolTip {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.bottom
                anchors.topMargin: 6
                show: ma.containsMouse
                text: circle.modelData.tooltipTitle || circle.modelData.title || circle.modelData.id || ""
            }
        }
    }

    W.TrayMenu {
        id: trayMenu
    }
}
