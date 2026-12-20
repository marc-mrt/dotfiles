import QtQuick
import QtQuick.Shapes
import "brightnessSteps.js" as BrightSteps
import "../../config"
import "../../services"
import "../ui" as W

// The strip under the cluster (spec user stories 22-28): Notifications
// toggle, compact brightness tile, Clipboard / Search / Media shortcuts
// Games (r5) and the Caffeine toggle, at root.stripRect. Total width
// 7 * 72 + 6 * gap = padLayout's stripW — every strip card is exactly one
// strip tile.
Row {
    id: root

    spacing: Metrics.tideGap
    property string focusedId: ""
    // The card the pane currently stands in for; Pad.qml sets it.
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
    // !Notifications.dnd (spec story 23).
    readonly property bool notifOn: !Notifications.dnd

    // The five square strip cards. Toggles carry their state in the look —
    // on: teal tint, teal border, full icon; off: dimmed icon — so an off
    // toggle never reads as a plain button (spec stories 27-28).
    component Tile72: W.Card {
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

        width: Metrics.tideStripTile
        height: Metrics.tideStripTile
        opacity: root.hiddenId === tile.gridId ? 0 : 1
        tide: true
        hot: ma.containsMouse || ma.pressed
        tint: isToggle && toggledOn ? Colors.alpha(Colors.accent, 0.30) : "transparent"
        // r3: base border comes from Card's shared tokens (one border for
        // every pad surface); toggle-on keeps its accent state cue.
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
            // r4 (Marc): hover/activation turns the icon white, not accent;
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

    Tile72 {
        id: notifications
        gridId: "notifications"
        icon: root.notifOn ? "bell" : "bell-off"
        label: "Notifications"
        isToggle: true
        toggledOn: root.notifOn
        onActivated: Notifications.toggleDnd()
    }

    // Brightness as one compact tile (round 2): sun icon over the
    // percentage. A click cycles 25/50/75/100 (next step above the
    // current value, wrap); the wheel nudges ±5, and nudge() stays for
    // Pad.qml's keyboard focus path. The wheel goes through a plain
    // NoButton MouseArea: this Qt build's WheelHandler never fires on
    // the pad's toplevel (verified live 2026-12-20), while MouseArea's
    // onWheel does. Writes go through LiveSetting, which debounces.
    // Hidden entirely when ddcutil found nothing; the Row then lays the
    // remaining cards left.
    Tile72 {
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

    Tile72 {
        id: clipboard
        gridId: "clipboard"
        icon: "clipboard"
        label: "Clipboard"
        onActivated: PanelState.toggleInline("clipboard")
    }
    Tile72 {
        id: search
        gridId: "search"
        icon: "search"
        label: "Search"
        onActivated: PanelState.inlineOpen = "search"
    }
    Tile72 {
        id: media
        gridId: "media"
        icon: "play"
        label: "Media"
        onActivated: PanelState.toggleInline("media")
    }
    Tile72 {
        id: games
        gridId: "games"
        icon: "gamepad-2"
        label: "Games"
        onActivated: PanelState.toggleInline("games")
    }
    Tile72 {
        id: caffeine
        gridId: "caffeine"
        icon: "coffee"
        label: "Caffeine"
        isToggle: true
        toggledOn: Caffeine.active
        onActivated: Caffeine.toggle()
    }
}
