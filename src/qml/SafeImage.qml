import QtQuick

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
    readonly property alias status: image.status
    readonly property alias decodedWidth: image.implicitWidth
    readonly property alias decodedHeight: image.implicitHeight

    // `bound` in the pixels of the screen. The cap keeps the memory for one picture small.
    readonly property int sharpBound: Math.max(bound, Math.min(1280, Math.round(bound * Screen.devicePixelRatio)))
    // The extra pixels make the picture sharper, not larger.
    readonly property real shrink: Math.min(1, bound / Math.max(1, image.implicitWidth, image.implicitHeight))

    implicitWidth: image.implicitWidth * shrink
    implicitHeight: image.implicitHeight * shrink
    clip: crop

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
    }
}
