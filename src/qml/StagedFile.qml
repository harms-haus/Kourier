import QtQuick
import org.kde.kirigami as Kirigami

// A file that goes with the next message, with a button to take it off.
Item {
    id: file

    required property Theme theme
    required property int index
    required property string fileUrl
    required property string thumbUrl

    readonly property bool isVideo: /\.(mp4|webm|3gp|3g2)$/i.test(fileUrl)

    signal removed()

    width: Kirigami.Units.gridUnit * 5
    height: width

    Rectangle {
        anchors.fill: parent
        radius: file.theme.cardRadius
        color: file.theme.colors.field
        visible: picture.status !== Image.Ready
    }

    SafeImage {
        id: picture
        anchors.fill: parent
        source: file.isVideo ? file.thumbUrl : file.fileUrl
        crop: true
        bound: 200
        radius: file.theme.cardRadius
    }

    Rectangle {
        anchors.centerIn: parent
        width: Kirigami.Units.gridUnit * 2
        height: width
        radius: width / 2
        color: file.theme.colors.scrim
        visible: file.isVideo

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            source: "media-playback-start"
            color: file.theme.colors.scrimInk
            isMask: true
        }
    }

    PillButton {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Kirigami.Units.smallSpacing / 2
        theme: file.theme
        size: file.theme.smallIconButton
        fill: file.theme.colors.scrim
        ink: file.theme.colors.scrimInk
        icon.name: "dialog-close"
        text: "Remove file"
        onClicked: file.removed()
    }
}
