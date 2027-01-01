import QtQuick
import org.kde.kirigami as Kirigami

// Takes a file off the message. In the corner of its picture, so it has the colors for that.
PillButton {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: Kirigami.Units.smallSpacing / 2
    size: theme.smallIconButton
    fill: theme.colors.scrim
    ink: theme.colors.scrimInk
    icon.name: "dialog-close"
}
