import QtQuick
import "../../config"
import "../../services"
import "../ui" as W

// The strip under the cluster (spec user stories 22-28): Notifications
// toggle, inline brightness slider, Clipboard / Search / Media shortcuts
// and the Caffeine toggle, at root.stripRect. Total width 5 * 72 + 216 +
// 5 * gap = 646 = padLayout's stripW — the layout counts the slider as
// exactly three strip tiles.
Row {
    id: root

    spacing: Metrics.tideGap

    // Notifications is DND inverted: toggle on = notifications shown =
    // !Notifications.dnd (spec story 23).
    readonly property bool notifOn: !Notifications.dnd

    // The five square strip cards. Toggles carry their state in the look —
    // on: teal tint, teal border, full icon; off: dimmed icon and label —
    // so an off toggle never reads as a plain button (spec stories 27-28).
    component Tile72: W.Card {
        id: tile

        property string icon
        property string label
        // Whether this card is a state toggle at all (vs a plain shortcut).
        property bool isToggle: false
        property bool toggledOn: false
        signal activated

        width: Metrics.tideStripTile
        height: Metrics.tideStripTile
        tide: true
        hot: ma.containsMouse || ma.pressed
        tint: isToggle && toggledOn ? Colors.alpha(Colors.accent, 0.30) : "transparent"
        border.color: isToggle && toggledOn ? Colors.alpha(Colors.accent, 0.55)
            : Colors.alpha(Colors.accent, hot ? 0.40 : 0.14)

        W.Icon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -10
            name: tile.icon
            size: Metrics.tideStripIcon
            color: !tile.isToggle || tile.toggledOn
                ? Colors.accent : Colors.alpha(Colors.accent, 0.4)
        }
        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.label
            color: !tile.isToggle || tile.toggledOn
                ? Colors.tideLabel : Colors.alpha(Colors.tideLabel, 0.45)
            font.family: "Inter"
            font.pixelSize: Metrics.tideLabelSmall
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.activated()
        }
    }

    Tile72 {
        icon: root.notifOn ? "bell" : "bell-off"
        label: "Notifications"
        isToggle: true
        toggledOn: root.notifOn
        onActivated: Notifications.toggleDnd()
    }

    // Brightness as one wide inline slider card: sun icon left, track with
    // knob, percentage right. Drag or scroll (WheelHandler needs no focus);
    // writes go through LiveSetting, which debounces. Hidden entirely when
    // ddcutil found nothing; the Row then lays the remaining cards left.
    W.Card {
        id: bright

        property real frac: Brightness.brightness / 100

        width: 3 * Metrics.tideStripTile
        height: Metrics.tideStripTile
        tide: true
        // Track MouseArea sits above this one, so hot must include both.
        hot: cardHover.containsMouse || cardHover.pressed
            || trackMa.containsMouse || trackMa.pressed
        visible: Brightness.available

        MouseArea {
            id: cardHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
        }
        W.Icon {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            name: "sun"
            size: Metrics.tideStripIcon
            color: Colors.accent
        }
        Item {
            id: track
            x: 52
            width: parent.width - 52 - 58
            height: parent.height
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: 2
                color: Colors.alpha(Colors.tideLabel, 0.14)
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * bright.frac
                height: 4
                radius: 2
                color: Colors.accent
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: parent.width * bright.frac - 7
                width: 14
                height: 14
                radius: 7
                color: Colors.tideLabel
            }
            MouseArea {
                id: trackMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: (m) => Brightness.setBrightness(
                    Math.max(0, Math.min(1, m.x / width)) * 100)
                onPositionChanged: (m) => {
                    if (trackMa.pressed)
                        Brightness.setBrightness(
                            Math.max(0, Math.min(1, m.x / width)) * 100)
                }
            }
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(bright.frac * 100) + "%"
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: Metrics.tideStateLine
            font.features: { "tnum": 1 }
        }
        WheelHandler {
            onWheel: (e) => Brightness.setBrightness(
                Math.max(0, Math.min(1, bright.frac + e.angleDelta.y / 2400)) * 100)
        }
    }

    Tile72 {
        icon: "clipboard"
        label: "Clipboard"
        onActivated: PanelState.toggleInline("clipboard")
    }
    Tile72 {
        icon: "search"
        label: "Search"
        onActivated: PanelState.inlineOpen = "search"
    }
    Tile72 {
        icon: "play"
        label: "Media"
        onActivated: PanelState.toggleInline("media")
    }
    Tile72 {
        icon: "coffee"
        label: "Caffeine"
        isToggle: true
        toggledOn: Caffeine.active
        onActivated: Caffeine.toggle()
    }
}
