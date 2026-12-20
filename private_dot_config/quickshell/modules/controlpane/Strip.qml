import QtQuick
import QtQuick.Shapes
import "brightnessSteps.js" as BrightSteps
import "../../config"
import "../../services"
import "../ui" as W

// The strip under the cluster: Notifications
// toggle, compact brightness card, Clipboard / Search / Media shortcuts
// Games and the Caffeine toggle, at root.stripRect. Total width
// 7 * 72 + 6 * gap = padLayout's stripW — every small card is exactly one
// small card.
Row {
    id: root

    spacing: Metrics.tideGap
    property string focusedId: ""
    // The card the panel host currently stands in for; ControlPane.qml sets it.
    property string hiddenId: ""
    readonly property var cards: [notifications, bright, clipboard, search, media, games, caffeine]

    function activate(id) {
        if (id === "brightness")
            return
        const items = [notifications, clipboard, search, media, games, caffeine]
        for (let i = 0; i < items.length; ++i) {
            if (items[i].gridId === id) {
                items[i].activate()
                return
            }
        }
    }

    // Notifications is DND inverted: toggle on = notifications shown =
    // !Notifications.dnd.
    readonly property bool notifOn: !Notifications.dnd

    // The five square small cards. Toggles carry their state in the look —
    // on: teal tint, teal border, full icon; off: dimmed icon — so an off
    // toggle never reads as a plain button.
    component SmallCard: W.Card {
        id: tile

        property string gridId: ""
        property string icon
        property string label
        // Whether this card is a state toggle at all (vs a plain shortcut).
        property bool isToggle: false
        property bool toggledOn: false
        // 0..1 draws a ring around the icon filled to that level; -1 hides it.
        property real level: -1
        signal activated

        function activate() {
            activated()
        }

        width: Metrics.smallCardSide
        height: Metrics.smallCardSide
        opacity: root.hiddenId === tile.gridId ? 0 : 1
        tide: true
        hot: ma.containsMouse || ma.pressed
        tint: isToggle && toggledOn ? Colors.alpha(Colors.accent, 0.30) : "transparent"
        // Base border comes from Card's shared tokens (one border for
        // every Control Pane surface); toggle-on keeps its accent state cue.
        border.color: isToggle && toggledOn ? Colors.alpha(Colors.accent, 0.55)
            : (hot ? tile.tideBorderHot : tile.tideBorder)

        Shape {
            visible: tile.level >= 0
            anchors.centerIn: parent
            width: 44
            height: 44
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "transparent"
                strokeColor: Colors.alpha(Colors.tideLabel, 0.12)
                strokeWidth: 3
                PathAngleArc { centerX: 22; centerY: 22; radiusX: 20; radiusY: 20
                    startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: tile.hot ? Colors.tideLabel : Colors.accent
                strokeWidth: 3
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 22; centerY: 22; radiusX: 20; radiusY: 20
                    startAngle: -90; sweepAngle: 360 * Math.max(0, Math.min(1, tile.level)) }
            }
        }
        W.Icon {
            anchors.centerIn: parent
            name: tile.icon
            size: Metrics.tideStripIcon
            // Hover/activation turns the icon white, not accent;
            // an on-toggle stays white, an off-toggle stays dimmed.
            color: tile.hot ? Colors.tideLabel
                : tile.isToggle && tile.toggledOn ? Colors.tideLabel
                : !tile.isToggle ? Colors.accent
                : Colors.alpha(Colors.accent, 0.4)
            Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
        }
        FocusRing {
            active: root.focusedId === tile.gridId
            radius: tile.radius
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.activate()
        }
    }

    SmallCard {
        id: notifications
        gridId: "notifications"
        icon: root.notifOn ? "bell" : "bell-off"
        label: "Notifications"
        isToggle: true
        toggledOn: root.notifOn
        onActivated: Notifications.toggleDnd()
    }

    // Brightness as one compact small card: sun icon over the
    // percentage. A click cycles 25/50/75/100 (next step above the
    // current value, wrap); the wheel nudges ±5, and nudge() stays for
    // ControlPane.qml's keyboard focus path. The wheel goes through a plain
    // NoButton MouseArea: this Qt build's WheelHandler never fires on
    // the Control Pane's toplevel (verified live 2026-12-20), while MouseArea's
    // onWheel does. Writes go through LiveSetting, which debounces.
    // Hidden entirely when ddcutil found nothing; the Row then lays the
    // remaining cards left.
    SmallCard {
        id: bright

        property real frac: Brightness.brightness / 100

        function nudge(delta) {
            Brightness.setBrightness(Math.max(0, Math.min(1, frac + delta * 0.05)) * 100)
        }

        gridId: "brightness"
        icon: "sun"
        label: Math.round(bright.frac * 100) + "%"
        level: bright.frac
        visible: Brightness.available
        onActivated: Brightness.setBrightness(BrightSteps.next(Math.round(bright.frac * 100)))
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton   // clicks belong to Tile72's ma
            onWheel: (e) => bright.nudge(e.angleDelta.y > 0 ? 1 : -1)
        }
    }

    SmallCard {
        id: clipboard
        gridId: "clipboard"
        icon: "clipboard"
        label: "Clipboard"
        onActivated: ControlPaneState.togglePanel("clipboard")
    }
    SmallCard {
        id: search
        gridId: "search"
        icon: "search"
        label: "Search"
        onActivated: ControlPaneState.panel = "search"
    }
    SmallCard {
        id: media
        gridId: "media"
        icon: "play"
        label: "Media"
        onActivated: ControlPaneState.togglePanel("media")
    }
    SmallCard {
        id: games
        gridId: "games"
        icon: "gamepad-2"
        label: "Games"
        onActivated: ControlPaneState.togglePanel("games")
    }
    SmallCard {
        id: caffeine
        gridId: "caffeine"
        icon: "coffee"
        label: "Caffeine"
        isToggle: true
        toggledOn: Caffeine.active
        onActivated: Caffeine.toggle()
    }
}
