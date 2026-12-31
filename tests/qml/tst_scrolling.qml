import QtQuick
import QtTest

// Where the messages are once everything has settled. The list goes to the newest message with a
// timer, up to four times in a row, so each test looks again after that.
WindowCase {
    name: "Scrolling"

    readonly property int settle: 300

    // Rows of different height, as in a real conversation. The list guesses the height of what is not
    // on the screen, so moving the view changes the height of the contents.
    function varied(i) {
        return Object.assign(message(i), { body: Array(1 + i * 7 % 60).fill("word").join(" ") })
    }

    function fill(count) {
        win.messageListModel.clear()
        for (let i = 0; i < count; i++) {
            win.messageListModel.append(varied(i))
        }
    }

    function start() {
        fill(100)
        win.messageListModel.setProperty(0, "reply_to", "m60")
        win.messageListModel.setProperty(0, "reply_name", "Quoted")
        wait(settle)
        atNewest()
    }

    function atNewest() {
        verify(messages.atYEnd, "shows the newest message")
        verify(win.userAtBottom)
        const item = messages.itemAtIndex(0)
        verify(item && Math.abs(item.y + item.height - messages.contentY - messages.height) < 1)
    }

    function staysAt(row) {
        for (const when of ["at once", "later"]) {
            const item = messages.itemAtIndex(row)
            verify(item && item.y + item.height > messages.contentY && item.y < messages.contentY + messages.height, `in view ${when}`)
            verify(!win.userAtBottom, when)
            wait(settle)
        }
    }

    function test_leaving_the_newest_message_lasts_data() {
        return [
            { tag: "quote", row: 60, go: () => mouseClick(find(messages.itemAtIndex(0), item => item.text === "Quoted")) },
            { tag: "home", row: 99, go: () => { messages.forceActiveFocus(Qt.TabFocusReason); keyClick(Qt.Key_Home) } },
            { tag: "page up", row: -1, go: () => {
                messages.forceActiveFocus(Qt.TabFocusReason)
                for (let i = 0; i < 4; i++) {
                    keyClick(Qt.Key_PageUp)
                }
            } }
        ]
    }

    function test_leaving_the_newest_message_lasts(data) {
        start()
        data.go()
        const row = data.row < 0 ? messages.currentIndex : data.row
        verify(row > 5)
        staysAt(row)

        // A message that comes in moves nothing either.
        win.messageListModel.insert(0, varied(200))
        waitForPolish(win)
        staysAt(row + 1)

        keyClick(Qt.Key_Tab)
        messages.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_End)
        wait(settle)
        atNewest()
    }

    // While the list is still on its way to the newest message
    function test_leaving_right_after_a_message_came_in_lasts() {
        start()
        win.messageListModel.insert(0, varied(200))
        messages.showMessage("m60")
        staysAt(61)
    }

    function test_new_messages_are_followed_at_the_bottom() {
        start()
        for (let i = 0; i < 3; i++) {
            win.messageListModel.insert(0, varied(250 + i))
            wait(settle)
            atNewest()
        }
    }

    function test_a_sent_message_is_followed() {
        start()
        win.outgoingText = "Hello"
        win.doSendMessage()
        win.messageListModel.insert(0, Object.assign(varied(201), { from_me: true, is_local: true, status: "sending" }))
        wait(settle)
        atNewest()
    }

    // Leaves the list moving.
    function swipe() {
        const touch = touchEvent(messages)
        const x = messages.width - 20
        touch.press(1, messages, x, 100).commit()
        for (let y = 120; y <= 300; y += 30) {
            wait(8)
            touch.move(1, messages, x, y).commit()
        }
        touch.release(1, messages, x, 300).commit()
    }

    function test_a_conversation_opens_at_its_newest_message_data() {
        return [
            { tag: "loaded", cached: false, moving: false },
            { tag: "in memory", cached: true, moving: false },
            { tag: "loaded, while scrolling", cached: false, moving: true },
            { tag: "in memory, while scrolling", cached: true, moving: true }
        ]
    }

    function test_a_conversation_opens_at_its_newest_message(data) {
        start()
        messages.showMessage("m60")
        if (data.moving) {
            swipe()
            verify(messages.moving)
        }
        verify(!win.userAtBottom)
        win.openConversation("c1", "Person 1")
        if (data.cached) {
            win.messageListModel.modelReset()
        } else {
            win.messageListModel.loading = true
            wait(50)
            fill(80)
            win.messageListModel.loading = false
        }
        wait(settle)
        atNewest()
    }
}
