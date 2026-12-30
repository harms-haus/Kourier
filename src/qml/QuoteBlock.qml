import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// The message that another one answers.
RowLayout {
    id: quote

    property string name
    property string body
    property color textColor: Kirigami.Theme.textColor

    signal clicked()

    // The bar would stretch the row otherwise.
    Layout.fillHeight: false
    spacing: Kirigami.Units.smallSpacing

    Rectangle {
        Layout.fillHeight: true
        Layout.preferredWidth: 3
        radius: 1
        color: quote.textColor
        opacity: 0.5
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Controls.Label {
            Layout.fillWidth: true
            text: quote.name
            textFormat: Text.PlainText
            color: quote.textColor
            font.bold: true
            font.pixelSize: bodyLabel.fontInfo.pixelSize
            elide: Text.ElideRight
            visible: text.length > 0
        }
        Controls.Label {
            id: bodyLabel
            Layout.fillWidth: true
            text: quote.body
            textFormat: Text.PlainText
            color: quote.textColor
            opacity: 0.8
            font: Kirigami.Theme.smallFont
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
