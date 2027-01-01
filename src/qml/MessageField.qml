import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kourier

// Text of several lines, which scrolls when it gets too long. Enter submits it, and with Shift it
// starts a new line.
Flickable {
    id: view

    required property Theme theme
    readonly property alias field: area
    // Takes pictures and files, where they are of use
    property Pasteboard pasteboard: null

    signal submitted()

    // `repeated` while a key is held down
    function paste(repeated) {
        if (!pasteboard || !pasteboard.paste(repeated)) {
            area.paste()
        }
    }

    implicitHeight: area.implicitHeight
    contentHeight: area.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    T.ScrollBar.vertical: ThinScrollBar {
        theme: view.theme
    }

    T.TextArea.flickable: T.TextArea {
        id: area

        implicitHeight: Math.max(contentHeight, placeholder.implicitHeight) + topPadding + bottomPadding
        topPadding: Math.round(Kirigami.Units.smallSpacing * 1.5)
        bottomPadding: topPadding
        rightPadding: Kirigami.Units.largeSpacing
        wrapMode: TextEdit.Wrap
        color: view.theme.colors.text
        placeholderTextColor: view.theme.colors.subtleText
        selectionColor: view.theme.colors.accent
        selectedTextColor: view.theme.colors.accentInk
        selectByMouse: true
        // An emoji from the picker replaces it, and the menu works on it.
        persistentSelection: true
        Keys.onPressed: event => {
            if (event.matches(StandardKey.Paste)) {
                event.accepted = true
                view.paste(event.isAutoRepeat)
            }
        }
        Keys.onReturnPressed: event => enter(event)
        Keys.onEnterPressed: event => enter(event)

        function enter(event) {
            event.accepted = !(event.modifiers & Qt.ShiftModifier)
            if (event.accepted) {
                view.submitted()
            }
        }

        Text {
            id: placeholder
            x: area.leftPadding
            y: area.topPadding
            width: area.width - area.leftPadding - area.rightPadding
            text: area.placeholderText
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font: area.font
            color: area.placeholderTextColor
            visible: area.length === 0 && area.preeditText.length === 0
        }

        SpellSwitch {
            id: speller
            field: area
            markColor: view.theme.colors.error
        }

        onPressed: event => menu.notePress(event)
        T.ContextMenu.onRequested: position => menu.request(position)
        FieldMenu {
            id: menu
            theme: view.theme
            field: area
            spelling: speller
            pasteboard: view.pasteboard
        }
    }
}
