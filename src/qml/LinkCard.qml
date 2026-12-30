import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// What a linked page says about itself. The page can lie, so the host comes from the link.
Rectangle {
    id: card

    property string title
    property string body
    property string host
    property string image

    signal clicked()

    implicitWidth: Kirigami.Units.gridUnit * 16
    implicitHeight: content.implicitHeight
    radius: Kirigami.Units.smallSpacing
    color: Kirigami.Theme.backgroundColor
    border.width: 1
    border.color: Qt.alpha(Kirigami.Theme.textColor, 0.15)

    ColumnLayout {
        id: content
        width: parent.width
        spacing: 0

        SafeImage {
            Layout.fillWidth: true
            Layout.margins: 1
            Layout.preferredHeight: Kirigami.Units.gridUnit * 8
            source: card.image
            bound: 640
            crop: true
            visible: card.image.length > 0 && status !== Image.Error
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Math.round(Kirigami.Units.smallSpacing / 2)

            Controls.Label {
                Layout.fillWidth: true
                text: card.title
                textFormat: Text.PlainText
                color: Kirigami.Theme.textColor
                font.bold: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Controls.Label {
                Layout.fillWidth: true
                text: card.body
                textFormat: Text.PlainText
                color: Kirigami.Theme.textColor
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                visible: text.length > 0
            }
            Controls.Label {
                Layout.fillWidth: true
                text: card.host
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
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
