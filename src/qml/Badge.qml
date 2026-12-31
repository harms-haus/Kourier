import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components
import "colors.js" as Colors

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

        readonly property color ink: Colors.inkOn(color)

        Text {
            anchors.centerIn: parent
            text: Components.NameUtils.initialsFromString(badge.name)
            textFormat: Text.PlainText
            color: circle.ink
            font.pixelSize: Math.round(badge.height * 0.42)
            visible: badge.hasInitials
        }
        Loader {
            anchors.centerIn: parent
            active: !badge.hasInitials
            sourceComponent: Kirigami.Icon {
                implicitWidth: Math.round(badge.width * 0.6)
                implicitHeight: implicitWidth
                source: badge.isGroup ? "group" : "user"
                isMask: true
                color: circle.ink
            }
        }
    }

    // Not Components.Avatar, which scales thin pictures up. See SafeImage.
    Loader {
        anchors.fill: parent
        active: badge.picture.length > 0
        sourceComponent: SafeImage {
            source: badge.picture
            bound: 200
            crop: true
            radius: width / 2
        }
    }
}
