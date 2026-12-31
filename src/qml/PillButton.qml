import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// The button of the window: a round icon, or a pill with a label when `display` shows one.
T.AbstractButton {
    id: button

    required property Theme theme
    property real size: theme.iconButton
    // Clear unless the button needs a surface of its own
    property color fill: "transparent"
    property color ink: theme.colors.subtleText
    property string toolTip: display === T.AbstractButton.IconOnly ? text : ""

    display: T.AbstractButton.IconOnly
    implicitWidth: display === T.AbstractButton.IconOnly ? size : implicitContentWidth + leftPadding + rightPadding
    implicitHeight: size
    leftPadding: display === T.AbstractButton.IconOnly ? 0 : size / 2
    rightPadding: leftPadding
    // A click leaves the cursor in the text.
    focusPolicy: Qt.TabFocus
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()

    Tip {
        theme: button.theme
        text: button.toolTip
        shown: button.hovered && !button.down
    }

    background: Rectangle {
        radius: height / 2
        color: button.down ? Qt.tint(button.fill, button.theme.colors.pressed(button.ink))
            : button.hovered ? Qt.tint(button.fill, button.theme.colors.hover(button.ink)) : button.fill
        border.width: button.visualFocus ? button.theme.focusWidth : 0
        border.color: button.ink
    }
    contentItem: Item {
        readonly property real besideLabel: button.display === T.AbstractButton.TextOnly ? 0
            : Kirigami.Units.iconSizes.smallMedium + row.spacing

        implicitWidth: besideLabel + label.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Kirigami.Units.mediumSpacing

            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: button.size > button.theme.smallIconButton ? Kirigami.Units.iconSizes.smallMedium : Kirigami.Units.iconSizes.small
                height: width
                source: button.icon.name
                color: button.ink
                isMask: true
                visible: button.display !== T.AbstractButton.TextOnly
            }
            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                // Long labels end in a narrow window.
                width: Math.min(implicitWidth, button.availableWidth - parent.parent.besideLabel)
                visible: button.display !== T.AbstractButton.IconOnly
                text: button.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font: button.font
                color: button.ink
            }
        }
    }
}
