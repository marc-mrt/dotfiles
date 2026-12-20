import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../../config"
import "../../../services"
import "../../ui" as W

// Lutris library in the panel host: cover grid in the Control Pane language. Tiles
// expose `selected` + `clicked()`, so the panel host's arrow/Enter walk reaches
// them like any row. Launching closes the Control Pane.
// shortcut: no filter field (typing in the Control Pane goes to Search); add one if
// the library outgrows a scroll.
ColumnLayout {
    id: root
    spacing: Metrics.panelSpacing

    readonly property int columns: 6
    readonly property real cellW: (root.width - (root.columns - 1) * Metrics.tideGap) / root.columns

    Component.onCompleted: Lutris.refresh()

    Text {
        visible: Lutris.games.length === 0
        Layout.fillWidth: true
        text: Lutris.loading ? "Loading library…"
            : Lutris.error !== "" ? Lutris.error
            : "No installed Lutris games found."
        color: Lutris.error !== "" ? Colors.destructive : Colors.tideSecondary
        font.family: "Inter"
        font.pixelSize: Metrics.tideStateLine
        wrapMode: Text.Wrap
    }

    Grid {
        Layout.fillWidth: true
        columns: root.columns
        spacing: Metrics.tideGap

        Repeater {
            model: Lutris.games

            W.Card {
                id: tile
                required property var modelData
                property bool selected: false
                function clicked() {
                    Lutris.launch(tile.modelData.id)
                    ControlPaneState.close()
                }

                width: root.cellW
                height: root.cellW * 1.5 + 40
                tide: true
                hot: ma.containsMouse || tile.selected

                ClippingRectangle {
                    id: plate
                    x: 6; y: 6
                    width: parent.width - 12
                    height: width * 1.5
                    radius: tile.radius - 4
                    color: "transparent"

                    Image {
                        id: art
                        anchors.fill: parent
                        source: tile.modelData.art ? tile.modelData.art.url : ""
                        asynchronous: true
                        fillMode: tile.modelData.art && tile.modelData.art.kind === "cover"
                            ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                        visible: status === Image.Ready
                    }
                    W.Icon {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        name: "gamepad-2"
                        size: Metrics.tideStripIcon
                        color: tile.hot ? Colors.tideLabel : Colors.accent
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: tile.modelData.name
                    color: tile.hot ? Colors.tideLabel : Colors.tideSecondary
                    font.family: "Inter"
                    font.pixelSize: Metrics.tideLabelSmall
                }

                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tile.clicked()
                }
            }
        }
    }
}
