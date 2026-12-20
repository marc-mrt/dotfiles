import QtQuick
import Quickshell

// Compositor blur behind a window's cards and nowhere else; the rest of the
// window stays sharp desktop. Use as the window's
// `BackgroundEffect.blurRegion: blur.region` (needs a Hyprland rule that
// leaves blur on for the window).
//
// Region.item would rebuild on an item's own geometry signals, but not on an
// ancestor's move or a Translate/scale, which is how cards slide, morph and
// fly. So every region is remapped once per frame while `active`.
Scope {
    id: root

    // Items to blur behind, each with a `radius`. Pass only fully opaque
    // cards: blur is all-or-nothing, so a fading card would show a
    // full-strength blur box around a faint fill.
    property var cards: []
    // Whose coordinates are the window's: its contentItem.
    property Item origin
    // Remap every frame while true; tie it to the window being mapped.
    property bool active: false

    // An empty blur region means the whole window, not no blur. One pixel
    // keeps it non-empty when no card qualifies.
    property Region sentinel: Region { x: 0; y: 0; width: 1; height: 1 }
    readonly property Region region: Region {
        regions: cardRegions.instances.concat([root.sentinel])
    }

    Variants {
        id: cardRegions
        model: root.cards
        delegate: Region {
            required property var modelData
            property rect mappedRect: Qt.rect(0, 0, 0, 0)

            function updateRect() {
                if (root.origin)
                    mappedRect = modelData.mapToItem(root.origin,
                        Qt.rect(0, 0, modelData.width, modelData.height))
            }

            Component.onCompleted: updateRect()

            x: Math.floor(mappedRect.x)
            y: Math.floor(mappedRect.y)
            width: Math.ceil(mappedRect.width)
            height: Math.ceil(mappedRect.height)
            // Scaled with the card, for cards inside a scaling parent.
            radius: modelData.width > 0
                ? Math.round(modelData.radius * mappedRect.width / modelData.width) : 0
        }
    }

    FrameAnimation {
        running: root.active
        onTriggered: {
            for (const region of cardRegions.instances)
                region.updateRect()
        }
    }
}
