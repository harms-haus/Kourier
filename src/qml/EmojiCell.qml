import QtQuick
import org.kde.kirigami as Kirigami

// One emoji to click. Lighter than a button, because the picker shows many.
Rectangle {
    id: cell

    property alias emoji: label.text
    property string name
    // The keyboard is here.
    property bool current: false
    property bool chosen: false
    readonly property alias hovered: mouse.containsMouse

    signal clicked()

    implicitWidth: Kirigami.Units.gridUnit * 2
    implicitHeight: implicitWidth
    radius: Kirigami.Units.cornerRadius
    color: chosen || hovered || mouse.pressed
        ? Qt.alpha(Kirigami.Theme.highlightColor, mouse.pressed ? 0.45 : 0.25)
        : "transparent"
    border.width: current ? 2 : 0
    border.color: Kirigami.Theme.highlightColor

    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.onPressAction: clicked()

    Text {
        id: label
        anchors.centerIn: parent
        color: Kirigami.Theme.textColor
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
