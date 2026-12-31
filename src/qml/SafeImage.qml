import QtQuick
import QtQuick.Shapes

// A picture from someone else, decoded to at most `bound` pixels on each side, or more on
// screens with a higher scale.
//
// Image.PreserveAspectFit and PreserveAspectCrop make Qt scale a small, thin picture *up* to
// `sourceSize`, which can take gigabytes. Image.Stretch never does, so this keeps the shape
// of the picture by its own size instead. Only pictures that pass here may be shown inline.
Item {
    id: box

    property url source
    property int bound: 400
    // Fill the whole area and cut off the rest, instead of fitting inside.
    property bool crop: false
    property real radius: 0
    property real topLeftRadius: radius
    property real topRightRadius: radius
    property real bottomLeftRadius: radius
    property real bottomRightRadius: radius
    readonly property alias status: image.status
    readonly property alias decodedWidth: image.implicitWidth
    readonly property alias decodedHeight: image.implicitHeight

    // Not of the screen, which on Wayland has the next whole number instead of 1.25.
    readonly property real scaling: Window.window?.devicePixelRatio ?? Screen.devicePixelRatio
    // `bound` in the pixels of the screen. The cap keeps the memory for one picture small.
    readonly property int sharpBound: Math.max(bound, Math.min(1280, Math.round(bound * scaling)))
    // The extra pixels make the picture sharper, not larger.
    readonly property real shrink: Math.min(1, bound / Math.max(1, image.implicitWidth, image.implicitHeight))

    implicitWidth: image.implicitWidth * shrink
    implicitHeight: image.implicitHeight * shrink
    clip: crop && !rounded

    // The software renderer cannot fill a shape with a picture, so it shows square corners.
    readonly property bool rounded: GraphicsInfo.api !== GraphicsInfo.Software
        && Math.max(topLeftRadius, topRightRadius, bottomLeftRadius, bottomRightRadius) > 0

    Image {
        id: image

        readonly property real across: implicitWidth > 0 ? box.width / implicitWidth : 0
        readonly property real down: implicitHeight > 0 ? box.height / implicitHeight : 0
        readonly property real factor: box.crop ? Math.max(across, down) : Math.min(across, down)

        anchors.centerIn: parent
        width: implicitWidth * factor
        height: implicitHeight * factor
        source: box.source
        fillMode: Image.Stretch
        sourceSize: Qt.size(box.sharpBound, box.sharpBound)
        asynchronous: true
        mipmap: true
        visible: !box.rounded
    }

    // Draws the decoded picture again, inside round corners. Cheaper than a layer for each picture.
    Loader {
        id: shape
        anchors.centerIn: parent
        width: Math.min(box.width, image.width)
        height: Math.min(box.height, image.height)
        active: box.rounded && image.status === Image.Ready
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillItem: image
                // Qt takes the pixels of the picture for those of the screen, so it draws it smaller by the scale.
                readonly property real enlarge: image.factor * box.scaling
                fillTransform: PlanarTransform.fromAffineMatrix(enlarge, 0, 0, enlarge,
                    (shape.width - image.width) / 2, (shape.height - image.height) / 2)

                PathRectangle {
                    width: shape.width
                    height: shape.height
                    topLeftRadius: box.topLeftRadius
                    topRightRadius: box.topRightRadius
                    bottomLeftRadius: box.bottomLeftRadius
                    bottomRightRadius: box.bottomRightRadius
                }
            }
        }
    }
}
