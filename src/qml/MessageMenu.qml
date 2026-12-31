import QtQuick

// What can be done with a message. The window has one, for the message it was opened on.
MenuPanel {
    id: menu

    // The main window
    required property var app
    // Goes away with its message.
    property MessageDelegate message: null

    // Without a place in the message, it opens at the pointer.
    function openFor(message, item, x, y) {
        this.message = message
        if (item) {
            popup(item, x, y)
        } else {
            popup(message)
        }
    }

    onMessageChanged: if (message === null) {
        close()
    }

    // Qt Quick only copies what is selected in a text item.
    readonly property TextInput clipboard: TextInput {}

    MenuEntry {
        theme: menu.theme
        text: "Reply"
        icon.name: "mail-reply-sender"
        enabled: menu.message?.canAnswer ?? false
        onTriggered: menu.message.reply()
    }
    MenuEntry {
        id: react
        theme: menu.theme
        text: "React…"
        icon.name: "smiley"
        enabled: menu.message?.canAnswer ?? false
        onTriggered: {
            // Beside the pointer, with room for a hand that is not quite steady
            const near = Application.styleHints.startDragDistance
            menu.message.chooseReaction(react, Qt.rect(pressX - near, pressY - near, near * 2, near * 2))
        }
    }
    MenuEntry {
        theme: menu.theme
        text: "Copy text"
        icon.name: "edit-copy"
        enabled: (menu.message?.body ?? "").length > 0
        onTriggered: {
            menu.clipboard.text = menu.message.body
            menu.clipboard.selectAll()
            menu.clipboard.copy()
        }
    }
    MenuEntry {
        theme: menu.theme
        text: "Delete message"
        icon.name: "edit-delete"
        enabled: menu.message?.canDelete ?? false
        onTriggered: menu.app.messageListModel.delete_message(menu.message.message_id)
    }
}
