import QtQuick
import QtTest

// The real window without a mouse.
WindowCase {
    name: "Keyboard"

    function test_tab_goes_from_the_left_to_the_right() {
        const menu = find(win.pageStack, item => item.text === "Menu" && item.click)
        const search = find(win.pageStack, item => item.placeholderText === "Search conversations…")
        const composer = find(win.pageStack, item => item.emojiRequested !== undefined)
        menu.forceActiveFocus(Qt.TabFocusReason)
        const stops = [search, conversations, messages]
        for (const stop of stops) {
            keyClick(Qt.Key_Tab)
            verify(isIn(win.activeFocusItem, stop), `${win.activeFocusItem} instead of ${stop}`)
        }
        keyClick(Qt.Key_Tab)
        verify(isIn(win.activeFocusItem, composer), String(win.activeFocusItem))
        for (const stop of stops.reverse()) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier)
            verify(isIn(win.activeFocusItem, stop), `back: ${win.activeFocusItem} instead of ${stop}`)
        }
    }

    function test_arrows_move_in_the_conversations_and_open_nothing() {
        const read = win.conversationList.read.length
        const marked = win.messageListModel.markedRead
        conversations.forceActiveFocus(Qt.TabFocusReason)
        compare(conversations.currentIndex, 0, "starts at the open one")
        verify(conversations.currentItem.current)
        const page = keys => {
            keys.forEach(key => keyClick(key))
            verify(inView(conversations))
            return conversations.currentIndex
        }
        compare(page([Qt.Key_Down, Qt.Key_Down]), 2)
        compare(page([Qt.Key_Up]), 1)
        compare(page([Qt.Key_End]), 29)
        compare(page([Qt.Key_Down]), 29, "stops at the end")
        verify(page([Qt.Key_PageUp]) < 27)
        compare(page([Qt.Key_Home]), 0)
        verify(page([Qt.Key_PageDown]) > 2)
        compare(win.selectedConversationId, "c0")
        compare(win.conversationList.read.length, read)
        compare(win.messageListModel.markedRead, marked)
    }

    function test_enter_and_space_open_a_conversation_data() {
        return [{ tag: "enter", key: Qt.Key_Return }, { tag: "space", key: Qt.Key_Space }]
    }

    function test_enter_and_space_open_a_conversation(data) {
        conversations.forceActiveFocus(Qt.TabFocusReason)
        for (let i = 0; i < 3; i++) {
            keyClick(Qt.Key_Down)
        }
        keyClick(data.key)
        compare(win.selectedConversationId, "c3")
        compare(win.selectedConversationName, "Person 3")
        verify(win.selectedPerson.isGroup)
    }

    // The model starts over when a message comes in, and the conversation moves to the top.
    function test_the_mark_stays_with_its_conversation() {
        conversations.forceActiveFocus(Qt.TabFocusReason)
        for (let i = 0; i < 4; i++) {
            keyClick(Qt.Key_Down)
        }
        win.conversationList.move(7, 0, 1)
        win.conversationList.modelReset()
        compare(conversations.currentIndex, 5)
        keyClick(Qt.Key_Return)
        compare(win.selectedConversationId, "c4")
    }

    function test_arrows_move_in_the_messages_and_enter_opens_the_menu() {
        messages.forceActiveFocus(Qt.TabFocusReason)
        compare(messages.currentIndex, 0, "starts at the newest")
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Up)
        compare(messages.currentIndex, 2)
        verify(messages.currentItem.current)
        verify(!win.messageMenu.visible)
        keyClick(Qt.Key_Return)
        tryVerify(() => win.messageMenu.opened)
        compare(win.messageMenu.message.message_id, "m2")
        keyClick(Qt.Key_Escape)
        tryVerify(() => !win.messageMenu.visible)
        verify(messages.activeFocus, "and the arrows work again")

        keyClick(Qt.Key_Home)
        compare(messages.currentIndex, 29)
        verify(inView(messages))
        verify(!win.userAtBottom)
        keyClick(Qt.Key_End)
        compare(messages.currentIndex, 0)
        verify(win.userAtBottom)
    }

    function test_a_key_never_acts_on_a_message_out_of_view_data() {
        const all = []
        for (const [name, key] of [["enter", Qt.Key_Return], ["space", Qt.Key_Space], ["menu", Qt.Key_Menu]]) {
            for (const by of ["wheel", "arrivals"]) {
                all.push({ tag: `${name}, ${by}`, key: key, by: by })
            }
        }
        return all
    }

    // The first key brings the message back, and the next one opens its menu.
    function test_a_key_never_acts_on_a_message_out_of_view(data) {
        messages.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Up)
        const id = messages.currentItem.message_id
        compare(id, "m1")
        if (data.by === "wheel") {
            // The list may still be on its way to the newest message, and then a turn is lost.
            tryCompare(messages, "_scrollToLatestAttemptsRemaining", 0)
            wait(100)
            for (let i = 0; i < 40 && inView(messages); i++) {
                mouseWheel(messages, messages.width / 2, 100, 0, 240)
            }
            tryVerify(() => !messages.moving)
        } else {
            for (let i = 0; i < 40; i++) {
                win.messageListModel.insert(0, Object.assign(message(100 + i), {}))
            }
            tryVerify(() => messages.atYEnd)
        }
        wait(100)
        verify(!inView(messages))
        compare(messages.currentItem.message_id, id)

        keyClick(data.key)
        wait(50)
        verify(!win.messageMenu.visible)
        verify(inView(messages))
        verify(messages.currentItem.current, "with its ring")
        wait(200)
        verify(inView(messages), "and it stays there")
        keyClick(data.key)
        tryVerify(() => win.messageMenu.opened)
        compare(win.messageMenu.message.message_id, id)
    }

    function test_a_message_can_be_answered() {
        messages.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Return)
        tryVerify(() => win.messageMenu.opened)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(win.replyId, "m1")
        tryVerify(() => win.activeFocusItem.placeholderText === "Type a message…")
    }

    function test_one_menu_serves_all_messages() {
        messages.forceActiveFocus(Qt.TabFocusReason)
        for (const row of [0, 1]) {
            messages.goTo(row)
            messages.currentItem.openMenu()
            tryVerify(() => win.messageMenu.opened)
            compare(win.messageMenu.message.message_id, "m" + row)
            win.messageMenu.close()
        }
        // The menu goes away with its message.
        messages.currentItem.openMenu()
        tryVerify(() => win.messageMenu.opened)
        win.messageListModel.clear()
        tryVerify(() => !win.messageMenu.visible)
    }

    function test_the_header_shows_who_the_conversation_is_with() {
        const badge = () => {
            const page = win.pageStack.get(1)
            return find(page, item => item.isGroup !== undefined && item.picture !== undefined && !isIn(item, messages))
        }
        tryVerify(() => badge() !== null)
        compare(badge().name, "Person 0")
        verify(!badge().isGroup)
        // A picture comes later.
        win.conversationList.setProperty(0, "is_group_chat", true)
        tryVerify(() => badge().isGroup)
        win.closeConversation()
        compare(win.selectedPerson, null)
        tryVerify(() => badge() === null)
    }

    function test_a_notice_is_plain_text_and_only_a_few_stay() {
        const attack = '<img src="http://127.0.0.1:9/x">'
        for (let i = 0; i < 5; i++) {
            win.conversationList.failed(attack)
        }
        tryVerify(() => win.notices.opened)
        const labels = () => {
            const found = []
            find(win.notices.contentItem, item => {
                if (item.textFormat !== undefined) {
                    found.push(item)
                }
                return false
            })
            return found
        }
        compare(labels().length, 3)
        verify(labels().every(label => label.textFormat === Text.PlainText && label.text === attack))
        for (let left = 3; left > 0; left--) {
            waitForRendering(win.notices.contentItem)
            mouseClick(labels()[0])
            tryVerify(() => labels().length === left - 1)
        }
        tryVerify(() => !win.notices.visible)
    }

    function test_ctrl_f_shows_the_list_in_a_narrow_window_data() {
        return [{ tag: "narrow", width: 400 }, { tag: "wide", width: 1100 }]
    }

    function test_ctrl_f_shows_the_list_in_a_narrow_window(data) {
        win.width = data.width
        tryVerify(() => win.pageStack.wideMode === (data.width > 1000))
        win.pageStack.currentIndex = 1
        wait(300)
        keySequence(StandardKey.Find)
        tryVerify(() => win.activeFocusItem.placeholderText === "Search conversations…")
        compare(win.pageStack.currentIndex, data.width > 1000 ? 1 : 0)
        const field = win.activeFocusItem
        tryVerify(() => field.mapToItem(win.contentItem, 0, 0).x >= 0)
        wait(300)
        compare(win.activeFocusItem, field, "keeps the focus")
        keyClick(Qt.Key_A)
        compare(field.text, "a")
    }

    function test_the_window_can_be_narrow() {
        verify(win.minimumWidth <= 360)
        win.width = win.minimumWidth
        tryVerify(() => !win.pageStack.wideMode)
        const inside = item => {
            const at = item.mapToItem(win.contentItem, 0, 0)
            return at.x >= -0.5 && at.x + item.width <= win.width + 0.5
        }
        wait(300)
        const composer = find(win.pageStack, item => item.emojiRequested !== undefined)
        verify(inside(composer))
        verify(inside(messages.itemAtIndex(0)))
        // Back to the list
        keyClick(Qt.Key_Tab)
        win.pageStack.currentIndex = 0
        tryVerify(() => inside(conversations))
    }
}
