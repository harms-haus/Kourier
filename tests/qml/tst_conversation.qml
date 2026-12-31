import QtQuick
import QtTest
import "../../src/qml"

Item {
    id: root
    width: 300
    height: 100

    Theme { id: look }

    Component {
        id: item
        ConversationItem {
            index: 0; name: "Ann"; preview: "hi"; time: "now"; avatar_url: ""; colour: ""
            is_group_chat: false; conversation_id: "1"
            theme: look
            width: 300
        }
    }

    TestCase {
        name: "Conversation"
        when: windowShown

        function find(parent, matches) {
            for (const child of parent.children) {
                const found = matches(child) ? child : find(child, matches)
                if (found) {
                    return found
                }
            }
            return null
        }

        function test_only_unread_conversations_that_are_not_muted_stand_out_data() {
            return [
                { tag: "read", unread: false, muted: false, bold: false },
                { tag: "unread", unread: true, muted: false, bold: true },
                { tag: "unread and muted", unread: true, muted: true, bold: false }
            ]
        }

        function test_only_unread_conversations_that_are_not_muted_stand_out(data) {
            const row = createTemporaryObject(item, root, { unread: data.unread, muted: data.muted })
            compare(find(row, i => i.text === "Ann").font.weight, data.bold ? Font.Bold : Font.Normal)
            compare(find(row, i => i.objectName === "unreadDot").visible, data.bold)
            compare(find(row, i => i.objectName === "mutedMark").visible, data.muted)
        }
    }
}
