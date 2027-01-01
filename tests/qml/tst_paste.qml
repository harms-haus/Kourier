import QtQuick
import QtTest
import QtQuick.Templates as T

// Pasting pictures and files in the real window, on a stand-in for the clipboard.
// `tests/desktop/paste.sh` uses the real one.
WindowCase {
    name: "Paste"

    readonly property string picture: String(Qt.resolvedUrl("files/wide.png"))
    property var board
    property var composer
    property var field

    function begin() {
        board = win.pasteboard
        composer = find(win.pageStack, item => item.emojiRequested !== undefined)
        field = find(composer, item => item.placeholderText === "Type a message…")
        composer.focusField()
        tryVerify(() => field.activeFocus)
    }

    function copyText(text) {
        win.messageMenu.clipboard.text = text
        win.messageMenu.clipboard.selectAll()
        win.messageMenu.clipboard.copy()
    }

    function staged() {
        return Array.from({ length: win.stagedAttachments.count }, (_, i) => win.stagedAttachments.get(i).fileUrl)
    }

    function button(text) {
        return find(composer, item => item.visible && item.text === text && item.clicked !== undefined)
    }

    function keys() {
        return [
            { tag: "Ctrl+V", press: () => keyClick(Qt.Key_V, Qt.ControlModifier) },
            { tag: "Shift+Insert", press: () => keyClick(Qt.Key_Insert, Qt.ShiftModifier) }
        ]
    }

    function test_a_picture_waits_with_the_message_data() { return keys() }
    function test_a_picture_waits_with_the_message(data) {
        begin()
        board.holds = "picture"
        field.text = "look"
        win.replyTo("m1", "Ann", "lunch?")
        data.press()
        compare(field.text, "look")
        // Not ready yet, so nothing may be sent without it.
        verify(!button("Send").enabled)
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.sent, [])
        board.finish(picture)
        compare(staged(), [picture])
        compare(win.messageListModel.sent, [], "pasting never sends")
        const shown = find(composer, item => item.thumbUrl !== undefined)
        tryVerify(() => find(shown, item => item.status === Image.Ready))
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.sent, [picture + "|look"])
        compare(win.messageListModel.replies, ["m1"])
        compare(staged(), [])
        compare(board.discarded, [], "the chat shows it now")
    }

    function test_copied_files_are_added_as_they_are_data() { return keys() }
    function test_copied_files_are_added_as_they_are(data) {
        begin()
        board.holds = ["file:///a/moving.gif", "file:///a/photo.jpg", "file:///a/notes.pdf"]
        data.press()
        compare(staged(), board.holds)
        compare(field.text, "")
    }

    function test_text_stays_text_data() { return keys() }
    function test_text_stays_text(data) {
        begin()
        copyText("some text")
        field.text = ""
        composer.focusField()
        data.press()
        compare(field.text, "some text")
        compare(staged(), [])
        compare(board.pastes, 1)
    }

    function test_the_menu_pastes_too_data() {
        return [{ tag: "picture", holds: "picture" }, { tag: "text", holds: "text" }]
    }
    function test_the_menu_pastes_too(data) {
        begin()
        copyText(data.holds === "text" ? "some text" : "")
        board.holds = data.holds
        const menu = () => find(win.contentItem.T.Overlay.overlay, item => item.text === "Paste" && item.triggered !== undefined)
        mouseClick(field, 20, field.height / 2, Qt.RightButton)
        tryVerify(() => menu() !== null)
        compare(board.pastes, 0, "the contents are read only on a paste")
        verify(menu().enabled)
        waitForPolish(win)
        wait(300)
        mouseClick(menu())
        compare(board.pastes, 1)
        board.finish(picture)
        compare(staged(), data.holds === "text" ? [] : [picture])
        compare(field.text, data.holds === "text" ? "some text" : "")
    }

    function test_the_message_list_passes_it_on_data() {
        return [{ tag: "picture", holds: "picture", click: false }, { tag: "text", holds: "text", click: false },
            { tag: "after a click on a text", holds: "picture", click: true }]
    }
    function test_the_message_list_passes_it_on(data) {
        begin()
        copyText("some text")
        board.holds = data.holds
        if (data.click) {
            mouseClick(find(messages.itemAtIndex(2), item => item.selectByMouse !== undefined && item.hoveredLink !== undefined), 10, 8)
        } else {
            messages.forceActiveFocus(Qt.TabFocusReason)
        }
        verify(messages.activeFocus)
        keyClick(Qt.Key_V, Qt.ControlModifier)
        board.finish(picture)
        compare(staged(), data.holds === "text" ? [] : [picture])
        compare(field.text, data.holds === "text" ? "some text" : "")
        verify(field.activeFocus)
    }

    function test_search_fields_take_no_pictures_data() {
        return [{ tag: "conversations" }, { tag: "emoji" }, { tag: "gif" }]
    }
    function test_search_fields_take_no_pictures(data) {
        begin()
        board.holds = "picture"
        if (data.tag === "conversations") {
            find(win.pageStack, item => item.placeholderText === "Search conversations…").forceActiveFocus()
        } else if (data.tag === "emoji") {
            mouseClick(button("Emoji"))
            tryVerify(() => win.activeFocusItem.placeholderText === "Search emoji…")
        } else {
            mouseClick(button("Add a file or GIF"))
            tryVerify(() => button("GIF"))
            wait(300)
            mouseClick(button("GIF"))
            tryVerify(() => win.activeFocusItem.placeholderText === "Search KLIPY")
        }
        keyClick(Qt.Key_V, Qt.ControlModifier)
        compare(board.pastes, 0)
        compare(staged(), [])
    }

    function test_a_removed_one_is_deleted() {
        begin()
        board.holds = ["file:///a/1.png", "file:///a/2.png"]
        keyClick(Qt.Key_V, Qt.ControlModifier)
        waitForPolish(win)
        wait(50)
        mouseClick(button("Remove file"))
        compare(staged(), ["file:///a/2.png"])
        compare(board.discarded, ["file:///a/1.png"])
    }

    function test_it_never_goes_to_another_conversation_data() {
        return [
            { tag: "other chat", leave: () => win.openConversation("c1", "Person 1") },
            { tag: "there and back", leave: () => { win.openConversation("c1", "Person 1"); win.openConversation("c0", "Person 0") } },
            { tag: "logout", leave: () => win.closeConversation() }
        ]
    }
    function test_it_never_goes_to_another_conversation(data) {
        begin()
        board.holds = ["file:///a/1.png"]
        keyClick(Qt.Key_V, Qt.ControlModifier)
        board.holds = "picture"
        keyClick(Qt.Key_V, Qt.ControlModifier)
        data.leave()
        board.finish(picture) // Too late
        compare(staged(), [])
        compare(board.discarded, ["file:///a/1.png"])
        verify(!board.busy)
    }

    function test_a_check_can_be_stopped() {
        begin()
        board.holds = "picture"
        field.text = "look"
        keyClick(Qt.Key_V, Qt.ControlModifier)
        waitForPolish(win)
        wait(50)
        mouseClick(button("Stop pasting"))
        verify(!board.busy)
        verify(button("Send").enabled)
        board.finish(picture)
        compare(staged(), [])
    }

    // A test cannot hold a key down, so this starts right after the key.
    function test_a_held_key_says_so() {
        begin()
        keyClick(Qt.Key_V, Qt.ControlModifier)
        find(composer, item => item.field === field).paste(true)
        compare(board.repeats, [false, true])
    }

    function test_only_pictures_are_opened_data() {
        return [
            { tag: "document", url: "file:///a/private.docx", opens: false },
            { tag: "no ending", url: "file:///a/png", opens: false },
            { tag: "picture", url: picture, opens: true },
            { tag: "large letters", url: "file:///a/b.PNG", opens: true }
        ]
    }
    function test_only_pictures_are_opened(data) {
        begin()
        board.holds = [data.url]
        if (data.tag === "large letters") {
            ignoreWarning(/Cannot open/)
        }
        keyClick(Qt.Key_V, Qt.ControlModifier)
        const shown = find(composer, item => item.sharpBound !== undefined)
        compare(String(shown.source), data.opens ? data.url : "")
        wait(50)
    }

    function test_a_slow_picture_is_sent_without_a_preview() {
        begin()
        win.messageListModel.slow = [picture]
        board.holds = [picture]
        keyClick(Qt.Key_V, Qt.ControlModifier)
        compare(String(find(composer, item => item.sharpBound !== undefined).source), "")
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.sent, [picture + "|"])
    }

    function test_a_bad_picture_gives_a_note() {
        begin()
        board.failed("The picture is damaged.")
        tryVerify(() => win.notices.opened)
        compare(staged(), [])
    }

    function test_it_fits_a_narrow_window() {
        begin()
        win.width = 360
        win.pageStack.currentIndex = 1
        tryVerify(() => !win.pageStack.wideMode)
        wait(300)
        composer.focusField()
        board.holds = [picture, picture, picture, picture, picture]
        keyClick(Qt.Key_V, Qt.ControlModifier)
        board.holds = "picture"
        keyClick(Qt.Key_V, Qt.ControlModifier)
        waitForPolish(win)
        find(composer, item => {
            const at = item.mapToItem(win.contentItem, 0, 0)
            if (item.thumbUrl !== undefined) {
                verify(at.x >= 0 && at.x + item.width <= win.width && at.y + item.height <= win.height)
            }
            return false
        })
    }
}
