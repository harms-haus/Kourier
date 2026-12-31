import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// A round button inside the composer bar.
Controls.AbstractButton {
    id: button

    property real size: Kirigami.Units.gridUnit * 2
    // The main action has the accent color.
    property bool accent: false
    readonly property bool filled: accent && enabled

    Layout.alignment: Qt.AlignBottom
    implicitWidth: size
    implicitHeight: size
    // A click leaves the cursor in the text.
    focusPolicy: Qt.TabFocus
    opacity: enabled ? 1 : 0.5
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()

    Controls.ToolTip.text: text
    Controls.ToolTip.visible: hovered
    Controls.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        radius: height / 2
        color: button.filled ? Kirigami.Theme.highlightColor
            : Qt.alpha(Kirigami.Theme.textColor, button.down ? 0.2 : button.hovered ? 0.1 : 0)
        border.width: button.visualFocus ? 2 : 0
        border.color: button.filled ? Kirigami.Theme.textColor : Kirigami.Theme.highlightColor

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: button.filled && (button.hovered || button.down)
            color: Qt.alpha(Kirigami.Theme.highlightedTextColor, button.down ? 0.3 : 0.15)
        }
    }
    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.smallMedium
            height: width
            source: button.icon.name
            color: button.filled ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
        }
    }
}
