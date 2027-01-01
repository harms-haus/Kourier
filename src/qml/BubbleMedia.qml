import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// The picture or the video of a message. It reaches to the edges of the bubble, so it takes its corners.
Item {
    id: media

    required property Theme theme
    required property real maxWidth
    required property real maxHeight
    required property bool isVideo
    // A file, once there is one
    property string url
    property string thumbnail
    // As the model has it: "offered", "loading", "ready", "failed" or "refused"
    property string mediaState
    property int pixelWidth: 0
    property int pixelHeight: 0
    property bool sending: false

    property real topLeftRadius: 0
    property real topRightRadius: 0
    property real bottomLeftRadius: 0
    property real bottomRightRadius: 0

    signal opened()
    // Fetches a file that is not here yet.
    signal requested()
    signal cancelled()

    readonly property bool hasFile: url.length > 0
    // The size of the picture. The server says it before the file is here, so nothing jumps later.
    readonly property size natural: isVideo || !(pixelWidth > 0 && pixelHeight > 0 || picture.implicitWidth > 0)
        ? Qt.size(Kirigami.Units.gridUnit * 16, Kirigami.Units.gridUnit * 9)
        : pixelWidth > 0 && pixelHeight > 0 ? Qt.size(pixelWidth, pixelHeight)
        : Qt.size(picture.implicitWidth, picture.implicitHeight)
    readonly property real fit: Math.min(1, maxWidth / natural.width, maxHeight / natural.height)

    implicitWidth: Math.max(Kirigami.Units.gridUnit * 3, natural.width * fit)
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 3, natural.height * fit)

    Rectangle {
        anchors.fill: parent
        visible: picture.status !== Image.Ready || !picture.crop
        color: media.theme.colors.received
        topLeftRadius: media.topLeftRadius
        topRightRadius: media.topRightRadius
        bottomLeftRadius: media.bottomLeftRadius
        bottomRightRadius: media.bottomRightRadius
    }

    SafeImage {
        id: picture
        anchors.fill: parent
        source: media.isVideo ? media.thumbnail : media.url
        // The server can be wrong about the shape. The size stays, so that the chat does not jump, and
        // the picture is only cut where that takes away little.
        readonly property real across: parent.width / Math.max(1, implicitWidth)
        readonly property real down: parent.height / Math.max(1, implicitHeight)
        crop: media.isVideo || Math.max(across, down) < Math.min(across, down) * 1.1
        topLeftRadius: media.topLeftRadius
        topRightRadius: media.topRightRadius
        bottomLeftRadius: media.bottomLeftRadius
        bottomRightRadius: media.bottomRightRadius
    }

    MouseArea {
        anchors.fill: parent
        // Leaves the cancel button reachable during an upload.
        enabled: media.isVideo ? !media.sending : media.hasFile
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (media.hasFile) {
                media.opened()
            } else {
                media.requested()
            }
        }
    }

    // Only one of these is needed at a time, and a picture that is there needs none.
    Loader {
        anchors.centerIn: parent
        sourceComponent: media.sending || media.mediaState === "loading" ? spinner
            : media.isVideo ? play : media.mediaState === "failed" ? retry
            : media.mediaState === "refused" ? refusal : null
    }
    Loader {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: Kirigami.Units.largeSpacing
        active: media.isVideo
        sourceComponent: videoLabel
    }
    Loader {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Kirigami.Units.smallSpacing
        active: media.sending
        sourceComponent: cancel
    }

    Component {
        id: spinner

        Rectangle {
            implicitWidth: Kirigami.Units.gridUnit * 3
            implicitHeight: implicitWidth
            radius: width / 2
            color: media.theme.colors.scrim

            Spinner {
                anchors.centerIn: parent
                theme: media.theme
                ink: media.theme.colors.scrimInk
            }
        }
    }
    Component {
        id: play

        Rectangle {
            implicitWidth: Kirigami.Units.gridUnit * 3
            implicitHeight: implicitWidth
            radius: width / 2
            color: media.theme.colors.scrim

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.medium
                height: width
                source: media.mediaState === "failed" ? "view-refresh" : "media-playback-start"
                color: media.theme.colors.scrimInk
                isMask: true
            }
        }
    }
    Component {
        id: retry

        PillButton {
            theme: media.theme
            fill: media.theme.colors.field
            ink: media.theme.colors.text
            display: T.AbstractButton.TextBesideIcon
            icon.name: "view-refresh"
            text: "Load picture"
            focusPolicy: Qt.NoFocus
            onClicked: media.requested()
        }
    }
    Component {
        id: refusal

        Column {
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                objectName: "refusedIcon"
                anchors.horizontalCenter: parent.horizontalCenter
                width: Kirigami.Units.iconSizes.medium
                height: width
                source: "view-hidden"
                color: media.theme.colors.subtleText
                isMask: true
            }
            Text {
                text: "This picture cannot be shown"
                textFormat: Text.PlainText
                font: media.theme.captionFont
                color: media.theme.colors.subtleText
                // A small bubble only has room for the icon.
                visible: implicitWidth + Kirigami.Units.largeSpacing * 2 <= media.width
                    && Kirigami.Units.iconSizes.medium + implicitHeight * 2 <= media.height
            }
        }
    }
    Component {
        id: videoLabel

        Rectangle {
            implicitWidth: label.implicitWidth + Kirigami.Units.largeSpacing * 2
            implicitHeight: label.implicitHeight + Kirigami.Units.smallSpacing
            radius: height / 2
            color: media.theme.colors.scrim

            Text {
                id: label
                anchors.centerIn: parent
                text: media.mediaState === "failed" ? "Video failed. Click to retry." : "Video"
                textFormat: Text.PlainText
                font: media.theme.captionFont
                color: media.theme.colors.scrimInk
            }
        }
    }
    Component {
        id: cancel

        PillButton {
            theme: media.theme
            size: media.theme.smallIconButton
            fill: media.theme.colors.scrim
            ink: media.theme.colors.scrimInk
            icon.name: "dialog-close"
            text: "Cancel upload"
            focusPolicy: Qt.NoFocus
            onClicked: media.cancelled()
        }
    }
}
