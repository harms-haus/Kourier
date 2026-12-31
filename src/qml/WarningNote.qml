import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Something does not work, with a button for what can be done about it.
Rectangle {
    id: note

    required property Theme theme
    required property string text
    property string action

    signal triggered()

    implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: theme.popupRadius
    color: theme.colors.field

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        x: Kirigami.Units.largeSpacing
        width: parent.width - x * 2
        spacing: Kirigami.Units.largeSpacing

        AlertMark {
            ink: note.theme.colors.warning
            surface: note.color
        }
        Text {
            Layout.fillWidth: true
            text: note.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font: note.theme.captionFont
            color: note.theme.colors.text
        }
        PillButton {
            theme: note.theme
            size: note.theme.smallIconButton
            display: T.AbstractButton.TextOnly
            fill: note.theme.colors.selected
            ink: note.theme.colors.selectedInk
            text: note.action
            visible: text.length > 0
            onClicked: note.triggered()
        }
    }
}
