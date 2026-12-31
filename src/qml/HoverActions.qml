import QtQuick
import org.kde.kirigami as Kirigami

// Beside a message under the pointer: its buttons, and when it was sent. The time is on the side away
// from the bubble, or below the buttons where a wide bubble leaves no room for it there.
Grid {
    id: actions

    required property Theme theme
    required property string time
    required property bool fromMe
    required property bool hasButtons
    // Whether the time goes below the buttons
    required property bool stacked
    // The width there is
    required property real room

    signal react(Item button)
    signal reply()

    columns: stacked ? 1 : 2
    columnSpacing: Kirigami.Units.smallSpacing
    layoutDirection: fromMe ? Qt.RightToLeft : Qt.LeftToRight
    verticalItemAlignment: Grid.AlignVCenter
    horizontalItemAlignment: Grid.AlignHCenter

    Row {
        id: buttons
        visible: actions.hasButtons

        PillButton {
            id: reactButton
            theme: actions.theme
            size: actions.theme.smallIconButton
            focusPolicy: Qt.NoFocus
            icon.name: "smiley"
            text: "React"
            onClicked: actions.react(reactButton)
        }
        PillButton {
            theme: actions.theme
            size: actions.theme.smallIconButton
            focusPolicy: Qt.NoFocus
            icon.name: "mail-reply-sender"
            text: "Reply"
            onClicked: actions.reply()
        }
    }

    Text {
        id: label
        width: Math.min(implicitWidth, actions.room)
        text: actions.time
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font: actions.theme.captionFont
        color: actions.theme.colors.subtleText
    }
}
