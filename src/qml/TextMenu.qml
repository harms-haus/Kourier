import QtQuick
import org.kourier

// What can be done with the text of a field, with corrections for a misspelled word.
// It does the same as the menu of the KDE style, which cannot take our colors.
MenuPanel {
    id: menu

    // A TextInput or a TextEdit. It has to keep its selection while the menu has the focus.
    required property Item field
    // Turns spell checking on and off, for a field that has it
    property SpellSwitch spelling: null
    readonly property var checker: spelling ? spelling.checker : null
    property bool onMisspelled: false
    // Takes pictures and files for a field that has use for them
    property Pasteboard pasteboard: null
    property bool hasPicture: false
    readonly property bool secret: field.echoMode !== undefined && field.echoMode !== TextInput.Normal
    readonly property bool hasSelection: field.selectedText.length > 0
    property list<string> suggestions

    function openAt(x, y) {
        hasPicture = pasteboard !== null && pasteboard.can_paste()
        const at = field.positionAt(x, y)
        const onSelection = hasSelection && at >= field.selectionStart && at <= field.selectionEnd
        // This also tells the checker which word it is about, but it gives up the selection.
        suggestions = checker && checker.active && !onSelection ? checker.suggestions(at, 5) : []
        onMisspelled = !onSelection && checker !== null && checker.active && checker.wordIsMisspelled
        popup(field, x, y)
    }

    component Correction: MenuEntry {
        // Its place among the suggestions, of which there are at most five
        required property int place
        text: menu.suggestions[place] ?? ""
        font.bold: true
        visible: menu.onMisspelled && text.length > 0
        onTriggered: menu.checker.replaceWord(text)
    }
    Correction { theme: menu.theme; place: 0 }
    Correction { theme: menu.theme; place: 1 }
    Correction { theme: menu.theme; place: 2 }
    Correction { theme: menu.theme; place: 3 }
    Correction { theme: menu.theme; place: 4 }
    MenuEntry {
        theme: menu.theme
        text: "No suggestions"
        enabled: false
        visible: menu.onMisspelled && menu.suggestions.length === 0
    }
    MenuEntry {
        theme: menu.theme
        text: "Add to dictionary"
        visible: menu.onMisspelled
        onTriggered: menu.checker.addWordToDictionary(menu.checker.wordUnderMouse)
    }
    MenuEntry {
        theme: menu.theme
        text: "Ignore word"
        visible: menu.onMisspelled
        onTriggered: menu.checker.ignoreWord(menu.checker.wordUnderMouse)
    }
    MenuLine {
        theme: menu.theme
        visible: menu.onMisspelled
    }

    MenuEntry {
        theme: menu.theme
        text: "Undo"
        hint: "Ctrl+Z"
        icon.name: "edit-undo-symbolic"
        enabled: menu.field.canUndo
        visible: !menu.secret
        onTriggered: menu.field.undo()
    }
    MenuEntry {
        theme: menu.theme
        text: "Redo"
        hint: "Ctrl+Shift+Z"
        icon.name: "edit-redo-symbolic"
        enabled: menu.field.canRedo
        visible: !menu.secret
        onTriggered: menu.field.redo()
    }
    MenuLine {
        theme: menu.theme
        visible: !menu.secret
    }
    MenuEntry {
        theme: menu.theme
        text: "Cut"
        hint: "Ctrl+X"
        icon.name: "edit-cut-symbolic"
        enabled: menu.hasSelection
        visible: !menu.secret
        onTriggered: menu.field.cut()
    }
    MenuEntry {
        theme: menu.theme
        text: "Copy"
        hint: "Ctrl+C"
        icon.name: "edit-copy-symbolic"
        enabled: menu.hasSelection
        visible: !menu.secret
        onTriggered: menu.field.copy()
    }
    MenuEntry {
        theme: menu.theme
        text: "Paste"
        hint: "Ctrl+V"
        icon.name: "edit-paste-symbolic"
        enabled: menu.field.canPaste || menu.hasPicture
        onTriggered: {
            if (!menu.pasteboard || !menu.pasteboard.paste(false)) {
                menu.field.paste()
            }
        }
    }
    MenuEntry {
        theme: menu.theme
        text: "Delete"
        hint: "Del"
        icon.name: "edit-delete-symbolic"
        enabled: menu.hasSelection
        onTriggered: menu.field.remove(menu.field.selectionStart, menu.field.selectionEnd)
    }
    MenuEntry {
        theme: menu.theme
        text: "Select all"
        hint: "Ctrl+A"
        icon.name: "edit-select-all-symbolic"
        enabled: menu.field.length > 0
        onTriggered: menu.field.selectAll()
    }

    MenuLine {
        theme: menu.theme
        visible: menu.spelling !== null && menu.spelling.available
    }
    MenuEntry {
        theme: menu.theme
        text: "Spell check"
        checkable: true
        checked: menu.spelling !== null && menu.spelling.on
        visible: menu.spelling !== null && menu.spelling.available
        onTriggered: menu.spelling.on = checked
    }
}
