import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// The title of a panel, with a button and the picture of a person before it.
Item {
    id: header

    required property Theme theme
    property string title
    readonly property alias button: button
    // { picture, colour, isGroup } of whom the panel is about
    property var person: null

    implicitHeight: Kirigami.Units.gridUnit * 3

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: button.visible ? Kirigami.Units.largeSpacing : header.theme.panelPadding
        anchors.rightMargin: header.theme.panelPadding
        spacing: Kirigami.Units.largeSpacing

        PillButton {
            id: button
            theme: header.theme
        }
        Loader {
            Layout.preferredWidth: header.theme.headerAvatar
            Layout.preferredHeight: header.theme.headerAvatar
            active: header.person !== null
            visible: active
            sourceComponent: Badge {
                name: header.title
                picture: header.person.picture
                colour: header.person.colour
                isGroup: header.person.isGroup
            }
        }
        Text {
            Layout.fillWidth: true
            text: header.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font: header.theme.titleFont
            color: header.theme.colors.text
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
    }
}
