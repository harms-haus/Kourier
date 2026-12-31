import QtQuick
import org.kde.kirigami as Kirigami

// The square of something that is on or off.
Rectangle {
    id: box

    required property Theme theme
    required property bool checked

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    radius: Kirigami.Units.smallSpacing
    color: checked ? theme.colors.accent : "transparent"
    border.width: 2
    border.color: checked ? theme.colors.accent : theme.colors.subtleText

    Kirigami.Icon {
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.75)
        height: width
        source: "checkmark"
        color: box.theme.colors.accentInk
        isMask: true
        visible: box.checked
    }
}
