import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Where a video is. It lies on the picture, so it takes the colors for that.
T.Slider {
    id: bar

    required property Theme theme

    implicitWidth: Kirigami.Units.gridUnit * 6
    implicitHeight: Kirigami.Units.gridUnit * 1.5

    background: Rectangle {
        y: Math.round((bar.height - height) / 2)
        width: bar.width
        height: Kirigami.Units.smallSpacing
        radius: height / 2
        color: Qt.alpha(bar.theme.colors.scrimInk, 0.35)

        Rectangle {
            width: bar.handle.x + bar.handle.width / 2
            height: parent.height
            radius: parent.radius
            color: bar.theme.colors.scrimInk
        }
    }
    handle: Rectangle {
        x: bar.visualPosition * (bar.width - width)
        y: Math.round((bar.height - height) / 2)
        width: Kirigami.Units.gridUnit * (bar.hovered || bar.visualFocus || bar.pressed ? 0.9 : 0.7)
        height: width
        radius: width / 2
        color: bar.theme.colors.scrimInk
    }
}
