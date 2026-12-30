import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components

// A person's picture, or their initials on their color. Groups and bare numbers get an icon.
Item {
    id: badge

    property string name
    property string picture
    property string colour
    property bool isGroup: false

    // Anything but digits, spaces and punctuation counts as a letter.
    readonly property bool hasInitials: !isGroup
        && /[^\u0000-\u0040\u005b-\u0060\u007b-\u00bf]/.test(name)

    Accessible.role: Accessible.Graphic
    Accessible.name: name

    Rectangle {
        id: circle
        anchors.fill: parent
        radius: width / 2
        color: badge.colour.length > 0 ? badge.colour : Components.NameUtils.colorsFromString(badge.name)

        readonly property color ink: Kirigami.ColorUtils.brightnessForColor(color) === Kirigami.ColorUtils.Light
            ? "black" : "white"

        Text {
            anchors.centerIn: parent
            text: Components.NameUtils.initialsFromString(badge.name)
            textFormat: Text.PlainText
            color: circle.ink
            font.pixelSize: Math.round(badge.height * 0.42)
            visible: badge.hasInitials
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.round(badge.width * 0.6)
            height: width
            source: badge.isGroup ? "group" : "user"
            isMask: true
            color: circle.ink
            visible: !badge.hasInitials
        }
    }

    // Not Components.Avatar, which scales thin pictures up. See SafeImage.
    SafeImage {
        anchors.fill: parent
        source: badge.picture
        bound: 200
        crop: true
        visible: badge.picture.length > 0
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: Kirigami.ShadowedTexture {
            radius: badge.width / 2
        }
    }
}
