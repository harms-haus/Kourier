import QtQuick
import org.kourier

// The menu of a field, made when it is first needed. The field passes on two events:
//     onPressed: event => menu.notePress(event)
//     T.ContextMenu.onRequested: position => menu.request(position)
Loader {
    id: loader

    required property Theme theme
    required property Item field
    property SpellSwitch spelling: null
    property Pasteboard pasteboard: null
    readonly property bool open: item !== null && item.visible

    // For a mouse, Qt gives the place of the cursor and not of the pointer.
    property var pressedAt: null

    function notePress(event) {
        pressedAt = event.button === Qt.RightButton ? Qt.point(event.x, event.y) : null
    }

    function request(position) {
        active = true
        const at = pressedAt ?? position
        pressedAt = null
        item.openAt(at.x, at.y)
    }

    active: false
    sourceComponent: TextMenu {
        theme: loader.theme
        field: loader.field
        spelling: loader.spelling
        pasteboard: loader.pasteboard
    }
}
