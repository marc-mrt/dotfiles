import QtQuick
import "../../config"
import "../../services"
import "../ui" as W
import "armMachine.js" as ArmMachine

// The power rail beside the cluster (spec user stories 17-21): four square
// icon-only buttons filling the cluster height. Lock and Suspend run on the
// first click; Reboot and Power off arm on it and need a second click
// inside ArmMachine.CONFIRM_MS. One shared machine (armState) keeps at most
// one button armed; while armed the button turns amber with a ring that
// drains over the confirmation window (tide3-armed.png), driven by `now`
// which the tick timer keeps fresh while anything is armed.
Column {
    id: root

    spacing: Metrics.tideGap

    property var armState: ArmMachine.create()
    // Sample clock for the arm deadline, in ms. Refreshed on every press
    // and by the tick timer; the machine owns expiry, this only samples.
    property real now: 0
    readonly property real armFrac: ArmMachine.remaining(armState, now)
    property string focusedId: ""
    readonly property var cards: buttons.count === 4
        ? [buttons.itemAt(0), buttons.itemAt(1), buttons.itemAt(2), buttons.itemAt(3)] : []

    function press(id, confirm) {
        now = Date.now()
        const res = ArmMachine.click(armState, id, confirm, now)
        armState = res.state
        if (res.effect === "lock")
            Session.lock()
        else if (res.effect === "suspend")
            Session.suspend()
        else if (res.effect === "reboot")
            Session.reboot()
        else if (res.effect === "poweroff")
            Session.poweroff()
        // Every effect closes the pad: lock/suspend leave it closed, and
        // reboot/poweroff end the session anyway.
        if (res.effect !== "")
            PadState.close()
    }

    function activate(id) {
        for (let i = 0; i < buttons.count; ++i) {
            const button = buttons.itemAt(i)
            if (button && button.gridId === id) {
                button.activate()
                return
            }
        }
    }

    // Disarm when the pad closes, so a reopened pad never shows a live arm.
    Connections {
        target: PadState
        function onShownChanged() {
            if (!PadState.shown) {
                root.armState = ArmMachine.create()
                root.now = 0
            }
        }
    }

    Timer {
        running: root.armFrac > 0
        interval: 50
        repeat: true
        onTriggered: root.now = Date.now()
    }

    Repeater {
        id: buttons
        model: [
            { id: "lock", icon: "lock", confirm: false },
            { id: "suspend", icon: "moon", confirm: false },
            { id: "reboot", icon: "rotate-ccw", confirm: true },
            { id: "poweroff", icon: "power", confirm: true }
        ]

        W.Card {
            id: btn
            required property var modelData
            readonly property bool armed:
                root.armState.armed === modelData.id && root.armFrac > 0
            property string gridId: modelData.id

            function activate() {
                root.press(modelData.id, modelData.confirm)
            }

            width: root.width
            height: (root.height - 3 * root.spacing) / 4
            tide: true
            hot: ma.containsMouse || ma.pressed
            // Armed look per spec: amber tint over the glass fill, amber
            // border, amber icon (spec token list "armed").
            tint: armed ? Colors.alpha(Colors.tideAmber, 0.22) : "transparent"
            // r3: base border comes from Card's shared tokens (one border
            // for every pad surface); armed keeps its amber state cue.
            border.color: armed ? Colors.alpha(Colors.tideAmber, 0.55)
                : (hot ? btn.tideBorderHot : btn.tideBorder)

            W.Icon {
                anchors.centerIn: parent
                name: btn.modelData.icon
                size: Metrics.tideRailIcon
                // r4 (Marc): hover/activation turns the icon white, not
                // accent; armed keeps its amber state cue.
                color: btn.armed ? Colors.tideAmber
                    : btn.hot ? Colors.tideLabel : Colors.accent
                Behavior on color { ColorAnimation { duration: Metrics.durationFast } }
            }

            // Draining ring: 3px amber circle, ~76px, that empties clockwise
            // from the top as the arm runs out (prototype shell.qml ring).
            Canvas {
                id: ring
                visible: btn.armed
                anchors.centerIn: parent
                width: 76
                height: 76
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.strokeStyle = Colors.tideAmber
                    ctx.lineWidth = 3
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.arc(38, 38, 36,
                        -Math.PI / 2 + (1 - root.armFrac) * 2 * Math.PI, 1.5 * Math.PI)
                    ctx.stroke()
                }
                Connections {
                    target: root
                    function onArmFracChanged() { ring.requestPaint() }
                }
            }

            FocusRing {
                active: root.focusedId === btn.gridId
                radius: btn.radius
            }

            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: btn.activate()
            }
        }
    }
}
