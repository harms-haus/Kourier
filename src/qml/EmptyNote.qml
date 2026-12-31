import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// What to say where there is nothing to show.
ColumnLayout {
    id: note

    required property Theme theme
    property string icon
    required property string text
    property string explanation
    property color ink: theme.colors.text
    property color subtleInk: theme.colors.subtleText

    spacing: Kirigami.Units.largeSpacing

    Kirigami.Icon {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: Kirigami.Units.iconSizes.large
        Layout.preferredHeight: Kirigami.Units.iconSizes.large
        source: note.icon
        color: note.subtleInk
        isMask: true
        visible: note.icon.length > 0
    }
    Text {
        Layout.fillWidth: true
        text: note.text
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        font: note.theme.titleFont
        color: note.ink
    }
    Text {
        Layout.fillWidth: true
        text: note.explanation
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        font.family: note.theme.titleFont.family
        color: note.subtleInk
        visible: text.length > 0
    }
}
