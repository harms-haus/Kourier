import QtQuick

// The message that another one answers.
Rectangle {
    id: quote

    required property Theme theme
    property string name
    property string body
    property color ink: theme.colors.text

    signal clicked()

    implicitWidth: Math.max(nameLabel.implicitWidth, bodyLabel.implicitWidth) + theme.bubblePadding * 2
    implicitHeight: column.implicitHeight + theme.bubblePadding
    radius: theme.cardRadius

    Column {
        id: column
        anchors.verticalCenter: parent.verticalCenter
        x: quote.theme.bubblePadding
        width: parent.width - x * 2

        Text {
            id: nameLabel
            width: parent.width
            text: quote.name
            textFormat: Text.PlainText
            color: quote.ink
            font.family: quote.theme.captionFont.family
            font.pointSize: quote.theme.captionFont.pointSize
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            visible: text.length > 0
        }
        Text {
            id: bodyLabel
            width: parent.width
            text: quote.body
            textFormat: Text.PlainText
            color: quote.ink
            font: quote.theme.captionFont
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    TapHandler {
        // Keeps the tap from the message behind it.
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: quote.clicked()
    }
}
