import QtQuick
import org.kde.kirigami as Kirigami

// An exclamation mark in a circle, so that a problem has more than a color.
Rectangle {
    id: mark

    required property color ink
    required property color surface

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    radius: width / 2
    color: ink

    Text {
        anchors.centerIn: parent
        text: "!"
        textFormat: Text.PlainText
        color: mark.surface
        font.pixelSize: Math.round(mark.height * 0.8)
        font.weight: Font.Bold
    }
}
