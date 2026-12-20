import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../../config"
import "../../ui" as W

// One list row in a Panel — the Sound panel's device row, named.
// Every panel body (Sound, Wi-Fi, Bluetooth, System's lists) draws rows in
// this one shape: a 68px card that tints accent when it is the active
// choice and lightens under the pointer, a 26px icon slot, an Inter 20
// label with a 15px secondary line under it. The secondary line doubles as
// ListRow's action preview: `subHover` swaps in on hover (a row about to
// disconnect says so in destructive red before the click), exactly like
// W.ListRow's statusHover but in the tide palette.
//
// Trailing controls (a lock glyph, a forget button) ride the default
// property and sit after the label; their own MouseAreas take clicks
// before the row's.
//
// Keyboard cursor (modules/controlpane/PanelHost.qml): `selected` reads the same as
// hover, and `clicked` is what activateSelected() fires.
Rectangle {
    id: root

    property string icon: ""
    // A second vendored Lucide name drawn behind `icon` in the same slot —
    // the wifi signal levels read as cutouts of one full wifi (ListRow's
    // iconBack, same nesting: z:-1 puts it behind this Icon's own
    // MultiEffect so the levelled glyph's strokes land on top).
    property string iconBack: ""
    // A real theme/icon URL (app icons) takes the place of `icon` when set.
    property url iconSource: ""
    property string label: ""
    // Active rows tint their label and glyph with the accent.
    property bool active: false
    // Secondary line under the label; empty hides it.
    property string sub: ""
    // Swaps in over `sub` while hovered/selected. Empty means the sub says
    // the same thing whether or not you're pointing at it.
    property string subHover: ""
    property color subHoverColor: Colors.accent

    property bool selected: false
    readonly property bool highlighted: root.selected || rowMa.containsMouse || rowHover.hovered
    signal clicked

    default property alias trailing: trailingRow.data

    implicitHeight: 68
    radius: 8
    color: root.active ? Colors.alpha(Colors.accent, 0.14)
        : root.highlighted ? Colors.alpha(Colors.tideLabel, 0.08)
        : Colors.alpha(Colors.tideLabel, 0.04)
    border.width: root.active ? 1 : 0
    border.color: Colors.alpha(Colors.accent, 0.45)
    Behavior on color { ColorAnimation { duration: Metrics.durationFast } }

    // First, and accepting clicks only: the texts and icons after accept
    // none, so clicks fall through to here, while the trailing slot's own
    // MouseAreas sit above it and take theirs first.
    MouseArea {
        id: rowMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    // rowMa stops reporting hover once the pointer is over a trailing
    // button (that button's MouseArea grabs instead), which would hide a
    // hover-revealed button out from under itself. HoverHandler is passive:
    // it tracks the pointer regardless of who grabbed.
    HoverHandler { id: rowHover }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 12
        spacing: 16

        Item {
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            Layout.alignment: Qt.AlignVCenter

            IconImage {
                anchors.fill: parent
                visible: root.iconSource.toString().length > 0
                source: root.iconSource
            }
            W.Icon {
                anchors.centerIn: parent
                visible: root.iconSource.toString().length === 0 && root.icon !== ""
                name: root.icon
                size: 26
                color: root.active ? Colors.accent : Colors.tideSecondary

                W.Icon {
                    visible: root.iconBack !== ""
                    z: -1
                    name: root.iconBack
                    color: root.active ? Colors.alpha(Colors.accent, 0.3)
                        : Colors.alpha(Colors.tideSecondary, 0.35)
                    size: 26
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.label
                color: root.active ? Colors.accent : Colors.tideLabel
                font.family: "Inter"
                font.pixelSize: 20
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                visible: root.sub !== "" || root.subHover !== ""
                text: root.highlighted && root.subHover !== "" ? root.subHover : root.sub
                color: root.highlighted && root.subHover !== ""
                    ? root.subHoverColor : Colors.tideSecondary
                font.family: "Inter"
                font.pixelSize: 15
                elide: Text.ElideRight
                Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
            }
        }

        RowLayout {
            id: trailingRow
            Layout.alignment: Qt.AlignVCenter
            spacing: 8
        }
    }
}
