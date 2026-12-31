import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// The rows of the conversation list. The arrow keys only move the focus mark. Enter opens.
ListView {
    id: list

    // The main window
    required property var app
    readonly property Theme theme: app.theme

    // Where the arrow keys are. The model starts over with every new message, and then the same
    // conversation can be in another row.
    property string currentId

    function goTo(row) {
        currentIndex = Math.max(0, Math.min(count - 1, row))
        positionViewAtIndex(currentIndex, ListView.Contain)
        currentId = currentItem ? currentItem.conversation_id : ""
    }

    function open() {
        if (currentItem) {
            app.openConversation(currentItem.conversation_id, currentItem.name, currentItem.person)
        }
    }

    model: app.conversationList
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    activeFocusOnTab: count > 0
    highlightFollowsCurrentItem: false
    currentIndex: -1
    Accessible.role: Accessible.List
    Accessible.name: "Conversations"

    onAtYEndChanged: {
        if (atYEnd && count > 0 && !app.conversationList.loading) {
            app.conversationList.load_more()
        }
    }

    onActiveFocusChanged: {
        if (activeFocus) {
            goTo(app.conversationList.row_of(currentId.length > 0 ? currentId : app.selectedConversationId))
        }
    }
    Connections {
        target: list.app.conversationList
        function onModelReset() {
            list.currentIndex = list.app.conversationList.row_of(list.currentId)
        }
    }
    Keys.onPressed: event => {
        const page = Math.max(1, Math.floor(height / Math.max(1, currentItem ? currentItem.height : height)) - 1)
        event.accepted = true
        switch (event.key) {
        case Qt.Key_Up: goTo(currentIndex - 1); break
        case Qt.Key_Down: goTo(currentIndex + 1); break
        case Qt.Key_PageUp: goTo(currentIndex - page); break
        case Qt.Key_PageDown: goTo(currentIndex + page); break
        case Qt.Key_Home: goTo(0); break
        case Qt.Key_End: goTo(count - 1); break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: open(); break
        default: event.accepted = false
        }
    }

    delegate: ConversationItem {
        width: list.width
        theme: list.theme
        highlighted: conversation_id === list.app.selectedConversationId
        current: list.activeFocus && ListView.isCurrentItem
        onClicked: list.app.openConversation(conversation_id, name, person)
        // A picture can arrive after the conversation was opened. Later, because a row that is used
        // again for another conversation gets its values one by one.
        onPersonChanged: Qt.callLater(tellHeader)
        function tellHeader() {
            if (highlighted) {
                list.app.selectedPerson = person
            }
        }
    }

    Kirigami.WheelHandler {
        target: list
    }
    T.ScrollBar.vertical: ThinScrollBar {
        theme: list.theme
    }
}
