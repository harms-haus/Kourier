import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// A handle without a track, which is thin until the pointer is near.
T.ScrollBar {
    id: bar

    required property Theme theme
    readonly property real idleOpacity: 0.8

    implicitWidth: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    padding: Kirigami.Units.smallSpacing / 2
    minimumSize: Math.min(1, Kirigami.Units.gridUnit * 2 / Math.max(1, height))
    visible: size < 1 && policy !== T.ScrollBar.AlwaysOff

    contentItem: Item {
        Rectangle {
            anchors.right: parent.right
            width: bar.hovered || bar.pressed ? parent.width : Math.round(parent.width / 2)
            height: parent.height
            radius: width / 2
            color: bar.theme.colors.subtleText
            opacity: bar.hovered || bar.pressed ? 1 : bar.idleOpacity
        }
    }
}
