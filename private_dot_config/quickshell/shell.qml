//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "./modules"
import "./services"
import "./config"
import "./modules/ui" as W

ShellRoot {
    // A QML singleton only exists once something references it, and nothing
    // in the UI reads HyprOverrides — it is write-only, keeping the
    // generated hypr lua file in step with the sliders. Naming it here is
    // what brings it (and Mouse, which it watches) to life at startup.
    readonly property var hyprOverrides: HyprOverrides

    // SUPER+SPACE / SUPER+Tab (see hypr/lua/key_bindings.lua) run these via
    // `qs ipc call pad ...` without needing a dedicated global-shortcut
    // protocol. toggleOverview opens straight to the meta-info overview
    // (was SUPER+W / SUPER+SPACE-drun); toggleWindows drives the dedicated
    // window switcher (services/SwitcherState.qml) — every SUPER+Tab press
    // re-invokes the same IPC call, which is what lets repeated presses
    // step the cycle (was SUPER+Tab/rofi).
    IpcHandler {
        target: "pad"
        function toggleOverview() {
            PadState.toggle()
        }
        function toggleWindows() {
            SwitcherState.cycle(1)
        }
        function toggleWindowsBack() {
            SwitcherState.cycle(-1)
        }
        function openClipboard() {
            if (!PadState.shown)
                PadState.toggle()
            PanelState.inlineOpen = "clipboard"
        }
    }

    IpcHandler {
        target: "lutris"
        function toggle() {
            Lutris.toggle()
        }
    }

    // Capture (services/Capture.qml). The keybind toggles the toolbar; the
    // `capture` script calls the other three back as its work lands, which
    // is the only way the shell learns a file was saved or a recording
    // began or ended (contract: the script owns those processes, not us).
    IpcHandler {
        target: "capture"
        function toggleToolbar() {
            Capture.toggleToolbar()
        }
        function stopRecording() {
            Capture.stopRecording()
        }
        function thumbnail(path: string) {
            Capture.showThumbnail(path)
        }
        function recordingStarted(epoch: string) {
            Capture.recordingStarted(epoch)
        }
        function recordingStopped(path: string) {
            Capture.recordingStopped(path)
        }
    }

    // Pad — a real XDG toplevel, NOT a layer surface, and screen-sized.
    // Both halves of that matter:
    //
    // Toplevel, because a layer surface can never be "the focused window"
    // to Hyprland. It focuses one on map and typing lands there, but it
    // deliberately keeps its last-window pointer aimed at whatever was
    // focused before, so it knows where to hand focus back when the layer
    // goes away — and every visual cue reads that pointer, not keyboard
    // focus. The window underneath kept its active border, stayed undimmed
    // under dim_inactive, stayed at full inactive_opacity, and
    // `hyprctl activewindow` kept naming it. None of that is configurable;
    // it's what a layer surface *is*. As a toplevel, Hyprland focuses this
    // on map like any other window and all of the above just happens.
    //
    // Screen-sized, because a floating toplevel cannot resize itself after
    // it maps — measured: Hyprland keeps the size it configured at map
    // time and ignores every later implicitWidth/implicitHeight change. A
    // card-sized window would therefore be frozen at whatever size it
    // opened with, killing the 576->768 search growth. Sizing the window
    // to the whole screen sidesteps that completely: the window never
    // changes size, only the card inside it does, which is plain QML
    // layout that Hyprland never sees.
    //
    // The full-screen input region also does what the old layer overlay
    // was widened to do: with input:follow_mouse = 1 (hypr/lua/options.lua)
    // any pixel this doesn't cover is one where drifting the mouse hands
    // focus to the window underneath, out from under the pad you're still
    // typing into. Nothing to carve out here — notifWin below is on the
    // overlay layer, which renders above windows, so it stays visible and
    // clickable over this without needing a hole.
    //
    // Positioning, float/pin and border suppression come from the
    // `quickshell-pad` rule in hypr/lua/window_rules.lua, matched on this
    // window's class (org.quickshell).
    FloatingWindow {
        id: padWin
        screen: Quickshell.screens[0]
        // Stays mapped through the exit fade (modules/Pad.qml's `fading`).
        visible: PadState.shown || padContent.fading
        title: "quickshell-pad"

        implicitWidth: padWin.screen.width
        implicitHeight: padWin.screen.height
        color: "transparent"

        // Compositor blur only behind visible cards (the rest stays sharp
        // desktop); needs the quickshell-pad rule to leave blur on. Region.item
        // rebuilds on the item's geometry signals, but not on ancestor or
        // Translate/scale changes. Remap every frame so open/close transforms,
        // the pane's morph and the thumbnail slide all stay aligned.
        Variants {
            id: padCardRegions
            model: padContent.blurCards
            delegate: Region {
                required property var modelData
                property rect mappedRect: Qt.rect(0, 0, 0, 0)

                function updateRect() {
                    mappedRect = modelData.mapToItem(padContent,
                        Qt.rect(0, 0, modelData.width, modelData.height))
                }

                Component.onCompleted: updateRect()

                x: Math.floor(mappedRect.x)
                y: Math.floor(mappedRect.y)
                width: Math.ceil(mappedRect.width)
                height: Math.ceil(mappedRect.height)
                radius: modelData.width > 0
                    ? Math.round(modelData.radius * mappedRect.width / modelData.width) : 0
            }
        }
        FrameAnimation {
            running: padWin.visible
            onTriggered: {
                for (const region of padCardRegions.instances)
                    region.updateRect()
            }
        }
        // An empty blur region means the whole window, not no blur. One visible
        // pixel keeps the region non-empty after the thumbnails slide away.
        Region { id: padBlurSentinel; x: 0; y: 0; width: 1; height: 1 }
        BackgroundEffect.blurRegion: Region {
            regions: padCardRegions.instances.concat([padBlurSentinel])
        }

        Pad {
            id: padContent
            anchors.fill: parent
        }
    }

    // Window switcher — same screen-sized/pinned/no-border toplevel trick
    // as padWin above (and matched by the same "quickshell-pad" class rule
    // in hypr/lua/window_rules.lua, since it shares the org.quickshell
    // class), but its own window and content. SwitcherState only moves a
    // highlight while cycling; real focus doesn't move until Enter/click
    // (modules/WindowSwitcher.qml).
    FloatingWindow {
        id: switcherWin
        screen: Quickshell.screens[0]
        visible: SwitcherState.shown
        title: "quickshell-window-switcher"

        implicitWidth: switcherWin.screen.width
        implicitHeight: switcherWin.screen.height
        color: "transparent"

        WindowSwitcher {
            anchors.fill: parent
        }
    }

    // Library — the same real-toplevel trick as the switcher, with independent state.
    FloatingWindow {
        id: lutrisWin
        screen: Quickshell.screens[0]
        visible: Lutris.shown
        title: "quickshell-lutris"

        implicitWidth: lutrisWin.screen.width
        implicitHeight: lutrisWin.screen.height
        color: "transparent"

        LutrisPanel {
            anchors.fill: parent
        }
    }

    // Notification stack — independent of the pad, same split as the OSD
    // below: fires regardless of whether the pad is open, so a notification
    // during a fullscreen video is still seen. Overlay layer, which puts it
    // above ordinary windows and therefore above padWin too — that's what
    // lets it keep working unchanged while the pad covers the screen.
    // Unfocusable, so clicking a card can't take focus off the pad.
    // Bottom-right, sized to content (not full-width), so it blocks clicks
    // to the desktop underneath only where content actually renders.
    PanelWindow {
        id: notifWin
        screen: Quickshell.screens[0]
        visible: Notifications.groups.length > 0

        anchors {
            bottom: true
            right: true
        }
        margins.bottom: 12
        // No right margin: the surface runs flush with the screen's edge,
        // so a card dragged rightward is bounded by the physical screen
        // rather than by an invisible surface edge just inside it. The
        // stack's rightMargin below holds the cards themselves at the
        // resting spot a 12px margin used to give them.
        margins.right: 0

        // A hairline of slack around the stack. The cards are content-sized
        // and this window was sized flush to them, which made a card's 1px
        // border the surface's outermost pixel row — confirmed by grabbing
        // the render: its first and last rows are the same border pixel.
        // That leaves the bottom border no tolerance at all for the
        // compositor's edge handling (this output runs at scale 2), and it
        // was the one going missing. Nothing here should ever be drawn
        // against the very edge of its own surface.
        readonly property int slack: 2
        // Empty surface to the LEFT of the cards, exactly as far as a swipe
        // can carry one (card width + the fling's 80px overshoot — see
        // NotificationStack's drag clamp and flingAway, keep in step), so a
        // dragged card travels over the desktop instead of being chopped by
        // the surface's own edge. Rightward there is nothing to reserve:
        // the screen edge is 14px away (12 margin + 2 slack) and is the
        // natural bound.
        readonly property int slideRoom: Metrics.notifCardWidth + 80
        // The + 12 puts back the width the old margins.right: 12 consumed
        // between the cards and the screen edge — with the margin gone it
        // has to be carried by the width instead, or the cards would rest
        // 12px too far left.
        implicitWidth: notifContent.implicitWidth + notifWin.slack * 2
            + notifWin.slideRoom + 12
        implicitHeight: notifContent.implicitHeight + notifWin.slack * 2
        exclusiveZone: 0
        focusable: false
        color: "transparent"

        // Input stays on the stack itself: without this the slideRoom strip
        // would swallow clicks aimed at the desktop underneath — the reason
        // this window is sized to its content at all.
        mask: Region { item: notifContent }

        WlrLayershell.layer: WlrLayer.Overlay

        // Blur behind each card, the pad's pattern (see padWin): remapped
        // every frame so slide-in and swipe offsets stay covered.
        Variants {
            id: notifCardRegions
            model: notifContent.blurCards
            delegate: Region {
                required property var modelData
                property rect mappedRect: Qt.rect(0, 0, 0, 0)

                function updateRect() {
                    mappedRect = modelData.mapToItem(notifContent,
                        Qt.rect(0, 0, modelData.width, modelData.height))
                }

                Component.onCompleted: updateRect()

                x: Math.floor(mappedRect.x + notifContent.x)
                y: Math.floor(mappedRect.y + notifContent.y)
                width: Math.ceil(mappedRect.width)
                height: Math.ceil(mappedRect.height)
                radius: modelData.radius
            }
        }
        FrameAnimation {
            running: notifWin.visible
            onTriggered: {
                for (const region of notifCardRegions.instances)
                    region.updateRect()
            }
        }
        Region { id: notifBlurSentinel; x: 0; y: 0; width: 1; height: 1 }
        BackgroundEffect.blurRegion: Region {
            regions: notifCardRegions.instances.concat([notifBlurSentinel])
        }

        NotificationStack {
            id: notifContent
            anchors.fill: parent
            anchors.margins: notifWin.slack
            // Left: the slideRoom strip. Right: 12 screen margin + slack —
            // the cards' resting right edge stays 14px from the screen,
            // exactly where margins.right: 12 plus a 2px inset put it.
            anchors.leftMargin: notifWin.slack + notifWin.slideRoom
            anchors.rightMargin: notifWin.slack + 12
        }
    }

    // Capture toolbar — bottom-centre like the OSD, but on the focused
    // monitor only and with exclusive keyboard focus: it is a modal pick
    // (Esc, Enter, arrows), so typing must not leak to the window under it.
    // Overlay layer so it sits above the pad and fullscreen windows alike.
    PanelWindow {
        id: captureToolbarWin
        screen: {
            const match = Quickshell.screens.find(s => s.name === Capture.toolbarScreen)
            return match ? match : Quickshell.screens[0]
        }
        visible: Capture.toolbarShown

        anchors.bottom: true
        margins.bottom: 64
        implicitWidth: captureToolbar.implicitWidth
        implicitHeight: captureToolbar.implicitHeight
        exclusiveZone: 0
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        W.Card {
            anchors.fill: parent

            CaptureToolbar {
                id: captureToolbar
                anchors.fill: parent
            }
        }
    }

    // Capture thumbnail — bottom-right, where macOS puts it, which is also
    // where notifWin lives. Rather than fight over the corner it stacks
    // just above the notification stack while that is mapped, so a
    // screenshot taken while a notification is showing hides neither.
    // Unfocusable for the same reason notifWin is.
    PanelWindow {
        id: captureThumbWin
        screen: Quickshell.screens[0]
        visible: Capture.thumbnailPath !== ""

        anchors {
            bottom: true
            right: true
        }
        margins.bottom: 12 + (notifWin.visible ? notifWin.implicitHeight + 8 : 0)
        margins.right: 12
        implicitWidth: captureThumb.implicitWidth
        implicitHeight: captureThumb.implicitHeight
        exclusiveZone: 0
        focusable: false
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay

        CaptureThumbnail {
            id: captureThumb
            anchors.fill: parent
        }
    }

    // Recording indicator — top-right, the spot a menu-bar stop button
    // would occupy if there were a bar. Overlay layer so a fullscreen
    // window can't hide the fact that the screen is being recorded.
    PanelWindow {
        id: recordingWin
        screen: Quickshell.screens[0]
        visible: Capture.recording

        anchors {
            top: true
            right: true
        }
        margins.top: 12
        margins.right: 12
        implicitWidth: recordingPill.implicitWidth
        implicitHeight: recordingPill.implicitHeight
        exclusiveZone: 0
        focusable: false
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay

        RecordingIndicator {
            id: recordingPill
            anchors.fill: parent
        }
    }

    // No HyprlandFocusGrab here anymore: that protocol exists to give a
    // layer surface something focus-shaped, and padWin is a real window
    // now — Hyprland focuses it on map like anything else, with no help.

    // OSD — transient toast for volume/brightness changes made outside
    // Quickshell (hardware keys, hypridle, other apps). Non-exclusive,
    // unfocusable, and collapses to 0 height while hidden so it never
    // reserves screen space or steals input.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: osdWin
            required property var modelData
            screen: modelData

            anchors {
                bottom: true
                left: true
                right: true
            }
            margins.bottom: 64
            implicitHeight: Osd.visible ? osdCard.implicitHeight : 0
            exclusiveZone: 0
            focusable: false
            color: "transparent"

            W.Card {
                id: osdCard
                visible: Osd.visible
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                implicitWidth: osdContent.implicitWidth + 32
                implicitHeight: osdContent.implicitHeight + 20

                OsdToast {
                    id: osdContent
                    anchors.centerIn: parent
                }
            }
        }
    }
}
