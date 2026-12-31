import QtQuick
import org.kde.kirigami as Kirigami
import "text.js" as TextTools

// Below a message that was not sent.
Row {
    id: note

    required property Theme theme

    spacing: Kirigami.Units.smallSpacing

    AlertMark {
        anchors.verticalCenter: parent.verticalCenter
        ink: note.theme.colors.error
        surface: note.theme.colors.panel
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: TextTools.deliveryName("failed")
        textFormat: Text.PlainText
        font.family: note.theme.captionFont.family
        font.pointSize: note.theme.captionFont.pointSize
        font.weight: Font.DemiBold
        color: note.theme.colors.error
    }
}
