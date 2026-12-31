import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// One line of text to type. What it is in draws the surface.
T.TextField {
    id: input

    required property Theme theme

    implicitWidth: Kirigami.Units.gridUnit * 6
    implicitHeight: contentHeight + topPadding + bottomPadding
    topPadding: Kirigami.Units.smallSpacing
    bottomPadding: topPadding
    verticalAlignment: TextInput.AlignVCenter
    color: theme.colors.text
    placeholderTextColor: theme.colors.subtleText
    selectionColor: theme.colors.accent
    selectedTextColor: theme.colors.accentInk
    selectByMouse: true
    persistentSelection: menu.open
    opacity: enabled ? 1 : 0.5

    Text {
        x: input.leftPadding
        width: input.width - input.leftPadding - input.rightPadding
        height: input.height
        verticalAlignment: Text.AlignVCenter
        text: input.placeholderText
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font: input.font
        color: input.placeholderTextColor
        visible: input.length === 0 && input.preeditText.length === 0
    }

    onPressed: event => menu.notePress(event)
    T.ContextMenu.onRequested: position => menu.request(position)
    FieldMenu {
        id: menu
        theme: input.theme
        field: input
    }
}
