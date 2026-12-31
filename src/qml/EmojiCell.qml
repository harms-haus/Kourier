import QtQuick
import org.kde.kirigami as Kirigami

// One emoji to click. Lighter than a button, because the picker shows many.
Rectangle {
    id: cell

    required property Theme theme
    property alias emoji: label.text
    property string name
    // The keyboard is here.
    property bool current: false
    property bool chosen: false
    readonly property alias hovered: mouse.containsMouse

    signal clicked()

    implicitWidth: Kirigami.Units.gridUnit * 2
    implicitHeight: implicitWidth
    radius: theme.tipRadius
    color: mouse.pressed ? theme.colors.pressed(theme.colors.text) : chosen ? theme.colors.selected
        : hovered ? theme.colors.hover(theme.colors.text) : "transparent"
    border.width: current ? 2 : 0
    border.color: chosen ? theme.colors.selectedInk : theme.colors.accent

    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.onPressAction: clicked()

    Text {
        id: label
        anchors.centerIn: parent
        color: cell.theme.colors.text
        textFormat: Text.PlainText
        font.family: Kirigami.Theme.defaultFont.family
        font.pixelSize: Math.round(Math.min(cell.width, cell.height) * 0.68)
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: cell.clicked()
    }
}
