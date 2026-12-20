import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"
import "../ui" as W
import "./tabs" as Tabs

// The one visible panel card. It starts on the source tile/strip card, flies
// to panelRect, then crossfades the source look for the real panel body.
// PanelState.inlineOpen owns which panel is open; these properties are only
// animation state. Back/Esc therefore reverse the same card without a second
// source of panel truth.
W.Card {
    id: pane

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

    Behavior on x { enabled: pane.behaviorEnabled; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: pane.behaviorEnabled; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on width { enabled: pane.behaviorEnabled; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: pane.behaviorEnabled; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on radius { enabled: pane.behaviorEnabled; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    Behavior on contentOpacity { enabled: pane.behaviorEnabled; NumberAnimation { duration: pane.closing ? 140 : 320; easing.type: Easing.OutCubic } }
    Behavior on sourceOpacity { enabled: pane.behaviorEnabled; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    function openFrom(rect, id, label, icon) {
        // Re-entrant call for the panel already flying in: ignore it. A
        // return flight (closing) or another panel restarts the morph.
        if (busy && !closing && panelId === id)
            return
        flyTimer.stop()
        settleTimer.stop()
        backTimer.stop()
        gridTimer.stop()
        doneTimer.stop()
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
        flyTimer.restart()
    }

    function close() {
        if (!visible || closing)
            return
        flyTimer.stop()
        settleTimer.stop()
        busy = true
        closing = true
        contentOpacity = 0
        backTimer.restart()
    }

    function reset() {
        flyTimer.stop()
        settleTimer.stop()
        backTimer.stop()
        gridTimer.stop()
        doneTimer.stop()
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

    Timer {
        id: flyTimer
        interval: 16
        onTriggered: {
            pane.behaviorEnabled = true
            pane.x = pane.panelRect.x
            pane.y = pane.panelRect.y
            pane.width = pane.panelRect.width
            pane.height = pane.panelRect.height
            pane.radius = Metrics.tideRadiusPanel
            pane.sourceOpacity = 0
            // Fade runs alongside the flight, not after it.
            pane.contentOpacity = 1
            settleTimer.restart()
        }
    }
    Timer {
        id: settleTimer
        interval: 320
        onTriggered: pane.busy = false
    }
    Timer {
        id: backTimer
        interval: 140
        onTriggered: {
            if (!pane.sourceRect)
                return
            pane.behaviorEnabled = true
            pane.sourceOpacity = 1
            pane.radius = Metrics.tideRadiusTile
            pane.x = pane.sourceRect.x
            pane.y = pane.sourceRect.y
            pane.width = pane.sourceRect.width
            pane.height = pane.sourceRect.height
            // The pane is see-through: the grid returns only once the
            // return flight is mostly over, so it never shows through.
            gridTimer.restart()
            doneTimer.restart()
        }
    }
    Timer {
        id: gridTimer
        interval: 150
        onTriggered: pane.gridOpacity = 1
    }
    Timer {
        id: doneTimer
        interval: 320
        onTriggered: {
            // Tiles fade back in as the pane lands on its source card.
            pane.gridOpacity = 1
            pane.visible = false
            pane.busy = false
            pane.closing = false
            pane.behaviorEnabled = false
            pane.panelId = ""
            pane.navItem = null
        }
    }

    // Blank card space must not reach the pad's outside-click handler.
    MouseArea { anchors.fill: parent }

    W.Icon {
        x: Metrics.tideTilePadding
        y: Metrics.tideTilePadding
        name: pane.morphIcon
        size: Metrics.tideTileIcon
        color: Colors.accent
        opacity: pane.sourceOpacity
    }
    Text {
        anchors.left: parent.left
        anchors.leftMargin: Metrics.tideTilePadding
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Metrics.tideTilePadding
        text: pane.morphLabel
        color: Colors.tideLabel
        font.family: "Inter"
        font.pixelSize: Metrics.tideLabelBig
        opacity: pane.sourceOpacity
    }

    Column {
        id: contentColumn
        anchors.fill: parent
        anchors.margins: 32
        spacing: 12
        opacity: pane.contentOpacity
        enabled: pane.contentOpacity > 0.5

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
                    onClicked: PanelState.close()
                }
            }
        }

        Text {
            id: panelTitle
            width: parent.width
            height: 64
            text: pane.morphLabel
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
                active: pane.visible && pane.panelId !== ""
                // Reused panel bodies carry their own TabHeader, whose title
                // would duplicate the pane title. Blank the title only: the
                // row holds the Wi-Fi/Bluetooth power and scan controls.
                onItemChanged: {
                    if (!item)
                        return
                    // Only TabHeader has a `title` string property and sits in
                    // a Layout; the first one found is the body's header.
                    const blankHeader = (it) => {
                        if (typeof it.title === "string" && it.title.length > 0
                                && it.Layout !== undefined) {
                            it.title = ""
                            // Header with no controls (Clipboard, Media) would
                            // leave an empty 42px row; hide it to close the gap.
                            if (it.children.length <= 1)
                                it.visible = false
                            return true
                        }
                        for (const child of it.children) {
                            if (blankHeader(child))
                                return true
                        }
                        return false
                    }
                    blankHeader(item)
                }
                sourceComponent: pane.panelId === "bluetooth" ? bluetoothComp
                    : pane.panelId === "network" ? networkComp
                    : pane.panelId === "volume" ? soundComp
                    : pane.panelId === "system" ? systemComp
                    : pane.panelId === "clipboard" ? clipboardComp
                    : pane.panelId === "media" ? mediaComp
                    : pane.panelId === "search" ? searchComp
                    : pane.panelId === "games" ? gamesComp : null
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
        if (!bodyFlick.interactive || !bodyLoader.item)
            return
        const top = item.mapToItem(bodyLoader.item, 0, 0).y
        if (top < bodyFlick.contentY)
            bodyFlick.contentY = top
        else if (top + item.height > bodyFlick.contentY + bodyFlick.height)
            bodyFlick.contentY = top + item.height - bodyFlick.height
    }

    function moveSelection(delta) {
        const items = navItems()
        if (items.length === 0)
            return
        const index = items.indexOf(navItem)
        navSelect(items[index === -1 ? (delta > 0 ? 0 : items.length - 1)
            : (index + delta + items.length) % items.length])
    }

    function nudge(delta) {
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
        if (navItem && typeof navItem.clicked === "function")
            navItem.clicked()
    }

    Component { id: bluetoothComp; Tabs.Bluetooth {} }
    Component { id: networkComp; Tabs.Network {} }
    Component { id: soundComp; SoundPanel {} }
    Component { id: systemComp; SystemMetrics {} }
    Component { id: clipboardComp; Tabs.Clipboard {} }
    Component { id: mediaComp; Tabs.Media {} }
    Component { id: searchComp; Search {} }
    Component { id: gamesComp; Tabs.Games {} }

    // The search view while a search morph is up. Pad.qml routes Up/Down/
    // Enter here while "search" is open (the body owns the selection
    // index, so it must not go through this pane's duck-typed nav walk).
    readonly property var searchBody: pane.panelId === "search" ? bodyLoader.item : null
}
