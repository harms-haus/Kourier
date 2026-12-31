import QtQml
import org.kde.sonnet as Sonnet

// Only for SpellSwitch, which loads it if it can.
QtObject {
    id: root

    required property var spelling
    readonly property bool wanted: settings.checkerEnabledByDefault
    readonly property var checker: marks.object

    readonly property Sonnet.Settings settings: Sonnet.Settings {}
    readonly property Instantiator marks: Instantiator {
        active: root.spelling.on
        delegate: Sonnet.SpellcheckHighlighter {
            active: true
            document: root.spelling.field.textDocument
            cursorPosition: root.spelling.field.cursorPosition
            selectionStart: root.spelling.field.selectionStart
            selectionEnd: root.spelling.field.selectionEnd
            misspelledColor: root.spelling.markColor
            onChangeCursorPosition: (start, end) => {
                root.spelling.field.cursorPosition = start
                root.spelling.field.moveCursorSelection(end, 0) // TextEdit.SelectCharacters
            }
        }
    }
}
