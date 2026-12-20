import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"
import "../ui" as W
import "./panels" as Panels

// The one visible panel card. It starts on the source big or small card, flies
// to panelRect, then crossfades the source look for the real panel body.
// ControlPaneState.panel owns which panel is open; these properties are only
// animation state. Back/Esc therefore reverse the same card without a second
// source of panel truth.
W.Card {
    id: panelHost

    property var panelRect: ({ x: 0, y: 0, width: 0, height: 0 })
    property var sourceRect: null
    property string panelId: ""
    property string morphLabel: ""
    property string morphIcon: ""
    property bool busy: false
    property bool closing: false
    property bool behaviorEnabled: false
    property real contentOpacity: 0
    property real sourceOpacity: 1
    property real gridOpacity: 1

    visible: false
    z: 40
    tide: true
    radius: Metrics.tideRadiusTile

    // The Morph. Open: one frame on the source card, then the card flies to
    // panelRect while the body fades in alongside; settled once the fade
    // is done. Back: the body fades out, the card flies back onto its
    // source, the grid returns partway through the flight (the card is
    // see-through, so the grid must not show through it for long), and the
    // card disappears once it has landed.
    readonly property int flightMs: 150
    readonly property int contentInMs: 160
    readonly property int contentOutMs: 70
    readonly property int gridReturnMs: 75
    readonly property int landMs: 160

    Behavior on x { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.flightMs; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.flightMs; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.flightMs; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.flightMs; easing.type: Easing.OutCubic } }
    Behavior on radius { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.flightMs; easing.type: Easing.OutCubic } }
    Behavior on contentOpacity { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.closing ? panelHost.contentOutMs : panelHost.contentInMs; easing.type: Easing.OutCubic } }
    Behavior on sourceOpacity { enabled: panelHost.behaviorEnabled; NumberAnimation { duration: panelHost.contentOutMs; easing.type: Easing.OutCubic } }

    function openFrom(rect, id, label, icon) {
        // Re-entrant call for the panel already flying in: ignore it. A
        // return flight (closing) or another panel restarts the morph.
        if (busy && !closing && panelId === id)
            return
        step.stop()
        sourceRect = { x: rect.x, y: rect.y, width: rect.width, height: rect.height }
        panelId = id
        morphLabel = label
        morphIcon = icon
        navItem = null
        behaviorEnabled = false
        closing = false
        contentOpacity = 0
        sourceOpacity = 1
        x = rect.x
        y = rect.y
        width = rect.width
        height = rect.height
        radius = Metrics.tideRadiusTile
        visible = true
        busy = true
        gridOpacity = 0
        // One frame on the source card before the Behaviors take over.
        step.go("fly", 16)
    }

    function close() {
        if (!visible || closing)
            return
        busy = true
        closing = true
        contentOpacity = 0
        step.go("back", contentOutMs)
    }

    function reset() {
        step.stop()
        visible = false
        busy = false
        closing = false
        behaviorEnabled = false
        contentOpacity = 0
        sourceOpacity = 1
        gridOpacity = 1
        panelId = ""
        navItem = null
    }

    // One timer drives every timed step; `next` names where it lands.
    Timer {
        id: step
        property string next: ""
        function go(target, ms) {
            next = target
            interval = ms
            restart()
        }
        onTriggered: {
            switch (next) {
            case "fly":
                panelHost.behaviorEnabled = true
                panelHost.x = panelHost.panelRect.x
                panelHost.y = panelHost.panelRect.y
                panelHost.width = panelHost.panelRect.width
                panelHost.height = panelHost.panelRect.height
                panelHost.radius = Metrics.tideRadiusPanel
                panelHost.sourceOpacity = 0
                panelHost.contentOpacity = 1
                go("settled", panelHost.contentInMs)
                break
            case "settled":
                panelHost.busy = false
                break
            case "back":
                if (!panelHost.sourceRect)
                    return
                panelHost.behaviorEnabled = true
                panelHost.sourceOpacity = 1
                panelHost.radius = Metrics.tideRadiusTile
                panelHost.x = panelHost.sourceRect.x
                panelHost.y = panelHost.sourceRect.y
                panelHost.width = panelHost.sourceRect.width
                panelHost.height = panelHost.sourceRect.height
                go("grid", panelHost.gridReturnMs)
                break
            case "grid":
                panelHost.gridOpacity = 1
                go("landed", panelHost.landMs - panelHost.gridReturnMs)
                break
            case "landed":
                panelHost.visible = false
                panelHost.busy = false
                panelHost.closing = false
                panelHost.behaviorEnabled = false
                panelHost.panelId = ""
                panelHost.navItem = null
                break
            }
        }
    }

    // Blank card space must not reach the Control Pane's outside-click handler.
    MouseArea { anchors.fill: parent }

    W.Icon {
        x: Metrics.tideTilePadding
        y: Metrics.tideTilePadding
        name: panelHost.morphIcon
        size: Metrics.tideTileIcon
        color: Colors.accent
        opacity: panelHost.sourceOpacity
    }
    Text {
        anchors.left: parent.left
        anchors.leftMargin: Metrics.tideTilePadding
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.tideTilePadding
        text: panelHost.morphLabel
        color: Colors.tideLabel
        font.family: "Inter"
        font.pixelSize: Metrics.tideLabelBig
        opacity: panelHost.sourceOpacity
    }

    Column {
        id: contentColumn
        anchors.fill: parent
        anchors.margins: 32
        spacing: 12
        opacity: panelHost.contentOpacity
        enabled: panelHost.contentOpacity > 0.5

        Item {
            id: backRow
            width: parent.width
            height: 48

            Rectangle {
                width: 104
                height: 48
                radius: 8
                color: backMa.containsMouse ? Colors.alpha(Colors.tideLabel, 0.08) : "transparent"

                Row {
                    anchors.centerIn: parent
                    spacing: 10
                    W.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-left"
                        size: 24
                        color: Colors.tideLabel
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Back"
                        color: Colors.tideLabel
                        font.family: "Inter"
                        font.pixelSize: 20
                    }
                }
                MouseArea {
                    id: backMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ControlPaneState.closePanel()
                }
            }
        }

        Text {
            id: panelTitle
            width: parent.width
            height: 64
            text: panelHost.morphLabel
            color: Colors.tideLabel
            font.family: "Inter"
            font.pixelSize: 54
        }

        Flickable {
            id: bodyFlick
            width: parent.width
            height: Math.max(0, contentColumn.height - backRow.height - panelTitle.height - 2 * contentColumn.spacing)
            clip: true
            contentWidth: width
            contentHeight: bodyLoader.height
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Loader {
                id: bodyLoader
                width: bodyFlick.width
                height: item ? item.implicitHeight : 0
                active: panelHost.visible && panelHost.panelId !== ""
                sourceComponent: panelHost.panelId === "bluetooth" ? bluetoothComp
                    : panelHost.panelId === "network" ? networkComp
                    : panelHost.panelId === "sound" ? soundComp
                    : panelHost.panelId === "system" ? systemComp
                    : panelHost.panelId === "clipboard" ? clipboardComp
                    : panelHost.panelId === "media" ? mediaComp
                    : panelHost.panelId === "search" ? searchComp
                    : panelHost.panelId === "games" ? gamesComp : null
            }
        }
    }

    // Same duck-typed nav-stop rule as the retired Overview: rows expose
    // selected + clicked, sliders/page bars expose nudge(). Re-walking the
    // visible body on every key avoids retaining delegates rebuilt by polls.
    property var navItem: null

    function navItems() {
        const out = []
        const walkTree = (it) => {
            if (!it.visible)
                return
            if (typeof it.nudge === "function"
                    || (it.selected !== undefined && typeof it.clicked === "function"))
                out.push(it)
            for (const child of it.children)
                walkTree(child)
        }
        if (bodyLoader.item)
            walkTree(bodyLoader.item)
        return out
    }

    function navSelect(item) {
        try {
            if (navItem)
                navItem.selected = false
        } catch (e) {
            // A live-list delegate was destroyed since the last keypress.
        }
        navItem = item
        item.selected = true
        if (bodyLoader.item)
            reveal(item.mapToItem(bodyLoader.item, 0, 0).y, item.height)
    }

    // Scroll the body so [top, top + height) (body coordinates) is visible.
    // Not during the open flight: the body is only a few px tall then, and
    // revealing would pin contentY to that sliver for good (the search card
    // opened showing results but no field).
    function reveal(top, height) {
        if (!bodyFlick.interactive || (busy && !closing))
            return
        if (top < bodyFlick.contentY)
            bodyFlick.contentY = top
        else if (top + height > bodyFlick.contentY + bodyFlick.height)
            bodyFlick.contentY = top + height - bodyFlick.height
    }

    // A body that keeps its own selection publishes where it sits
    // (selectionY/selectionHeight); keep it in view.
    Connections {
        target: bodyLoader.item
        ignoreUnknownSignals: true
        function onSelectionYChanged() { panelHost.revealBodySelection() }
        function onSelectionHeightChanged() { panelHost.revealBodySelection() }
    }
    function revealBodySelection() {
        const body = bodyLoader.item
        if (body && body.selectionY !== undefined)
            reveal(body.selectionY, body.selectionHeight)
    }

    // Keys reach the open Panel's body here. A body that keeps its own
    // selection (Search) defines moveSelection/activateSelected/nudge and
    // gets them directly; any other body is walked for nav stops.
    function bodyHandles(name) {
        return !!bodyLoader.item && typeof bodyLoader.item[name] === "function"
    }

    function moveSelection(delta) {
        if (bodyHandles("moveSelection"))
            return bodyLoader.item.moveSelection(delta)
        const items = navItems()
        if (items.length === 0)
            return
        const index = items.indexOf(navItem)
        navSelect(items[index === -1 ? (delta > 0 ? 0 : items.length - 1)
            : (index + delta + items.length) % items.length])
    }

    function nudge(delta) {
        if (bodyHandles("nudge"))
            return bodyLoader.item.nudge(delta)
        let target = navItem
        if (!target) {
            target = navItems().find(item => typeof item.nudge === "function")
            if (target)
                navSelect(target)
        }
        if (!target || typeof target.nudge !== "function")
            return false
        target.nudge(delta)
        return true
    }

    function activateSelected() {
        if (bodyHandles("activateSelected"))
            return bodyLoader.item.activateSelected()
        if (navItem && typeof navItem.clicked === "function")
            navItem.clicked()
    }

    Component { id: bluetoothComp; Panels.Bluetooth {} }
    Component { id: networkComp; Panels.Network {} }
    Component { id: soundComp; Panels.Sound {} }
    Component { id: systemComp; Panels.System {} }
    Component { id: clipboardComp; Panels.Clipboard {} }
    Component { id: mediaComp; Panels.Media {} }
    Component { id: searchComp; Panels.Search {} }
    Component { id: gamesComp; Panels.Games {} }
}
