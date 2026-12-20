import QtQuick
import QtQuick.Shapes
import "../../config"

// Every translucent bordered surface in the shell. Two variants, because
// the shell only ever has two: raised — a surface floating above content
// (the Control Pane, a notification, the OSD toast, the switcher board, a tooltip,
// a tray menu) — and sunken, a group of controls inset *into* one of those
// (every tab section, the overview's expansion slot).
//
// These were written out longhand at eight call sites, and the fill alpha
// had drifted to four values (.90 / .92 / .95 / .97) with the border alpha
// drifting separately (.08 / .10 / .14). None of that was deliberate: the
// comments around them explain carefully what an accent border *means*,
// but nothing ever said why a tooltip should be more opaque than a
// notification. One number per role, private to this file, so a new
// surface matches the rest for free.
//
// `accented` is the one variation that does carry meaning — an accent
// border says "this surface holds the compositor's focus", which is the
// Control Pane's alone (see modules/ControlPane.qml). Naming it keeps that cue explicit
// instead of an unexplained exception at one call site. Callers that need
// a different corner radius (the Control Pane and the switcher board use radiusLarge)
// just set `radius`; everything else takes the default for its variant.
Rectangle {
    id: root

    property bool sunken: false
    property bool accented: false
    property bool tide: false
    // Pointer over a tide card: stronger fill and border.
    property bool hot: false
    // Extra tint over the tide fill (toggle on / armed); transparent = none.
    property color tint: "transparent"

    // Every Control Pane surface — big, medium and small cards, thumbnails, tray,
    // panel host, search — shares ONE border, this one. Other components bind to
    // these tokens instead of writing another alpha copy; `hot` is the only
    // variation (state cues like armed amber and toggle-on accent remain
    // their own overrides on top of these).
    readonly property color tideBorder: Colors.alpha(Colors.tideLabel, 0.14)
    readonly property color tideBorderHot: Colors.alpha(Colors.tideLabel, 0.40)

    radius: root.tide ? Metrics.tideRadiusTile
        : root.sunken ? Metrics.radiusSection : Metrics.radiusCard
    color: root.tide ? "transparent" : root.sunken
        ? Colors.alpha(Colors.base, 0.45)
        : Colors.alpha(Colors.surface, 0.92)
    border.width: 1
    border.color: root.tide
        ? (root.hot ? root.tideBorderHot : root.tideBorder)
        : root.accented
        ? Colors.accent
        : Colors.alpha(Colors.text, root.sunken ? 0.06 : 0.10)
    Behavior on border.color { enabled: root.tide; ColorAnimation { duration: Metrics.durationFast } }

    // Diagonal glass fill, top-left lighter. A Rectangle gradient can only
    // run along an axis, hence the Shape.
    Shape {
        visible: root.tide
        z: -1   // under the Rectangle's border
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: root.width; y2: root.height
                GradientStop { position: 0; color: Qt.tint(root.hot ? Colors.tideFillTopHot : Colors.tideFillTop, root.tint) }
                GradientStop { position: 1; color: Qt.tint(root.hot ? Colors.tideFillBottomHot : Colors.tideFillBottom, root.tint) }
            }
            PathRectangle { width: root.width; height: root.height; radius: root.radius }
        }
    }
}
