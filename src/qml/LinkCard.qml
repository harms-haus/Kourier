import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// What a linked page says about itself. The page can lie, so the host comes from the link.
Rectangle {
    id: card

    required property Theme theme
    property color ink: theme.colors.text
    property string title
    property string body
    property string host
    property string image

    signal clicked()

    implicitWidth: Kirigami.Units.gridUnit * 17
    implicitHeight: content.implicitHeight
    radius: theme.cardRadius

    ColumnLayout {
        id: content
        width: parent.width
        spacing: 0

        SafeImage {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 8
            source: card.image
            bound: 640
            crop: true
            topLeftRadius: card.radius
            topRightRadius: card.radius
            visible: card.image.length > 0 && status !== Image.Error
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: card.theme.bubblePadding
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            spacing: Math.round(Kirigami.Units.smallSpacing / 2)

            Text {
                Layout.fillWidth: true
                text: card.title
                textFormat: Text.PlainText
                color: card.ink
                font.family: Kirigami.Theme.defaultFont.family
                font.pointSize: Kirigami.Theme.defaultFont.pointSize
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: card.body
                textFormat: Text.PlainText
                color: card.ink
                font: card.theme.captionFont
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: text.length > 0
            }
            Text {
                Layout.fillWidth: true
                Layout.topMargin: Math.round(Kirigami.Units.smallSpacing / 2)
                text: card.host
                textFormat: Text.PlainText
                color: card.ink
                font: card.theme.captionFont
                elide: Text.ElideMiddle
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }
}
