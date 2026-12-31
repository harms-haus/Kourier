import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// A search field in the shape of a pill.
Rectangle {
    id: pill

    required property Theme theme
    required property string hint
    // The field itself
    readonly property alias field: field
    readonly property alias text: field.text

    implicitWidth: Kirigami.Units.gridUnit * 8
    implicitHeight: Kirigami.Units.gridUnit * 2.25
    radius: height / 2
    color: theme.colors.field
    border.width: field.activeFocus ? theme.focusWidth : 0
    border.color: theme.colors.accent

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
        anchors.rightMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: "search"
            color: pill.theme.colors.subtleText
            isMask: true
        }
        InputField {
            id: field
            Layout.fillWidth: true
            Layout.fillHeight: true
            theme: pill.theme
            placeholderText: pill.hint
            inputMethodHints: Qt.ImhNoPredictiveText
            EnterKey.type: Qt.EnterKeySearch
            Accessible.name: pill.hint
            Accessible.searchEdit: true
        }
        PillButton {
            theme: pill.theme
            size: pill.theme.smallIconButton
            icon.name: "edit-clear"
            text: "Clear search"
            // A key for it exists already, and it would come between the field and what it finds.
            focusPolicy: Qt.NoFocus
            visible: field.length > 0
            onClicked: {
                field.clear()
                field.forceActiveFocus()
            }
        }
    }
}
