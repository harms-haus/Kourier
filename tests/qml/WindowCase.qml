import QtQuick
import QtTest

// The real window with 30 conversations and 30 messages, on the stand-in models in `stubs`.
TestCase {
    property var win
    property var conversations
    property var messages

    function init() {
        win = Qt.createComponent("../../src/qml/Main.qml").createObject(null)
        win.width = 1100
        for (let i = 0; i < 30; i++) {
            win.conversationList.append(conversation(i))
        }
        win.appState.logged_in = true
        win.visible = true
        win.openConversation("c0", "Person 0", { picture: "", colour: "#ff0000", isGroup: false })
        for (let i = 0; i < 30; i++) {
            win.messageListModel.append(message(i))
        }
        win.requestActivate()
        tryVerify(() => win.active)
        conversations = find(win.pageStack, item => item.currentId !== undefined)
        messages = find(win.pageStack, item => item.scrollToLatestMessage !== undefined)
        messages.scrollToLatestMessage()
        wait(50)
    }

    function cleanup() {
        win.actuallyQuit = true
        win.destroy()
    }

    function conversation(i) {
        return { name: "Person " + i, preview: "hi", time: "12:04", avatar_url: "", colour: "#00ff00", is_group_chat: i === 3,
            unread: i === 2, muted: false, conversation_id: "c" + i }
    }

    function message(i) {
        return {
            message_id: "m" + i, body: "Message " + i, from_me: false, sender_name: "Ann", sender_colour: "", avatar_url: "",
            shows_sender: false, group_place: "alone", is_media: false, is_info: false, is_local: false, is_start_of_day: false,
            media_url: "", media_state: "ready", thumbnail_url: "", mime_type: "", media_width: 0, media_height: 0,
            transport_type: 4, section_date: "Today", time: "12:04", status: "read", reply_to: "", reply_name: "", reply_text: "",
            link_url: "", link_host: "", link_title: "", link_text: "", link_image: "", reactions: "", shows_status: false
        }
    }

    function find(item, matches) {
        if (matches(item)) {
            return item
        }
        for (const child of item.children) {
            const found = find(child, matches)
            if (found) {
                return found
            }
        }
        return null
    }

    function isIn(item, parent) {
        for (; item; item = item.parent) {
            if (item === parent) {
                return true
            }
        }
        return false
    }

    function inView(list) {
        const item = list.currentItem
        return item.y >= list.contentY - 1 && item.y + item.height <= list.contentY + list.height + 1
    }
}
