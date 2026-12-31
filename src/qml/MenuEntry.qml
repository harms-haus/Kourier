import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// One line to click, in a menu or in the drawer.
T.MenuItem {
    id: entry

    required property Theme theme
    // A key that does the same
    property string hint
    readonly property bool lit: enabled && (highlighted || hovered || down)

    height: visible ? implicitHeight : 0
    implicitWidth: row.implicitWidth + (key.implicitWidth > 0 ? key.implicitWidth + Kirigami.Units.gridUnit : 0) + leftPadding + rightPadding
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
    horizontalPadding: Kirigami.Units.largeSpacing
    // The arrow keys of a menu stop only where Tab would.
    focusPolicy: visible && enabled ? Qt.TabFocus : Qt.NoFocus
    hoverEnabled: true
    Accessible.name: text
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()

    indicator: null
    arrow: null

    background: Rectangle {
        radius: entry.theme.popupRadius - Kirigami.Units.smallSpacing
        color: entry.down ? entry.theme.colors.pressed(entry.theme.colors.text)
            : entry.lit ? entry.theme.colors.hover(entry.theme.colors.text) : "transparent"
        border.width: entry.visualFocus ? entry.theme.focusWidth : 0
        border.color: entry.theme.colors.accent
    }
    contentItem: Item {
        opacity: entry.enabled ? 1 : 0.5

        Row {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            spacing: Kirigami.Units.largeSpacing

            TickBox {
                anchors.verticalCenter: parent.verticalCenter
                theme: entry.theme
                checked: entry.checked
                visible: entry.checkable
            }
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: entry.icon.name
                color: entry.theme.colors.subtleText
                isMask: true
                visible: entry.icon.name.length > 0
            }
            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: entry.text
                textFormat: Text.PlainText
                font: entry.font
                color: entry.theme.colors.text
            }
        }
        Text {
            id: key
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            text: entry.hint
            textFormat: Text.PlainText
            font: entry.theme.captionFont
            color: entry.theme.colors.subtleText
        }
    }
}
