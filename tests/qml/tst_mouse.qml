import QtQuick
import QtTest
import org.kde.kirigami as Kirigami

// Clicks in the real window, and what the keyboard does after them.
WindowCase {
    name: "Mouse"

    function composerField() {
        return find(win.pageStack, item => item.placeholderText === "Type a message…")
    }

    function textOf(row) {
        return find(messages.itemAtIndex(row), item => item.selectByMouse !== undefined && item.hoveredLink !== undefined)
    }

    function ringedRows() {
        const rows = []
        for (let i = 0; i < messages.count; i++) {
            if (messages.itemAtIndex(i)?.current) {
                rows.push(i)
            }
        }
        return rows
    }

    function clickText(row, button) {
        mouseClick(textOf(row), 10, 8, button)
    }

    function clickEdge(row, button) {
        const bubble = textOf(row).parent.parent
        mouseClick(bubble, bubble.width / 2, 2, button)
    }

    function clickBeside(row, button) {
        const item = messages.itemAtIndex(row)
        mouseClick(item, item.width - 30, item.height - 5, button)
    }

    function menuEntry(text) {
        return find(win.messageMenu.contentItem, item => item.text === text && item.triggered)
    }

    function menuOpens(id) {
        tryVerify(() => win.messageMenu.opened)
        compare(win.messageMenu.message.message_id, id)
        // The entries get their places with the next frame.
        waitForPolish(win)
    }

    function closeMenu() {
        keyClick(Qt.Key_Escape)
        tryVerify(() => !win.messageMenu.visible)
    }

    function starts() {
        return [
            { from: "composer", go: () => composerField().forceActiveFocus() },
            { from: "messages", go: () => { messages.forceActiveFocus(Qt.TabFocusReason); messages.goTo(1) } }
        ]
    }

    function cases(places) {
        const all = []
        for (const from of ["composer", "messages"]) {
            for (const place of places) {
                for (const row of [0, 3, 5]) {
                    all.push({ tag: `${place} of ${row}, from the ${from}`, from: from, place: place, row: row })
                }
            }
        }
        return all
    }

    function begin(data, button) {
        starts().find(start => start.from === data.from).go()
        ;({ text: clickText, edge: clickEdge, beside: clickBeside })[data.place](data.row, button)
    }

    // Where Enter would act on a message without a ring
    function enterDoesNothing() {
        for (const key of [Qt.Key_Return, Qt.Key_Space, Qt.Key_Menu]) {
            if (!composerField().activeFocus) {
                keyClick(key)
            }
        }
        wait(20)
        verify(!win.messageMenu.visible)
        compare(ringedRows(), [])
    }

    function test_a_click_marks_nothing_data() {
        return cases(["text", "edge", "beside"])
    }

    function test_a_click_marks_nothing(data) {
        begin(data, Qt.LeftButton)
        compare(ringedRows(), [])
        // The buttons go away with the pointer.
        mouseMove(win.contentItem, 5, 5)
        tryVerify(() => find(messages, item => item.text === "React" && item.clicked) === null)
        if (data.from === "composer" && data.place !== "text") {
            verify(composerField().activeFocus, "nothing there takes the focus")
            return
        }
        enterDoesNothing()
        // The arrow keys go on from the text that has the focus, or from where they were.
        const next = data.place === "text" ? data.row + 1 : 2
        keyClick(Qt.Key_Up)
        compare(ringedRows(), [next])
        keyClick(Qt.Key_Return)
        menuOpens("m" + next)
        closeMenu()
        compare(ringedRows(), [next], "the menu came from the keyboard")
    }

    function test_a_right_click_leaves_the_focus_data() {
        const all = []
        for (const data of cases(["text", "edge"])) {
            for (const end of ["escape", "copy"]) {
                all.push(Object.assign({}, data, { tag: data.tag + ", " + end, end: end }))
            }
        }
        return all
    }

    function test_a_right_click_leaves_the_focus(data) {
        begin(data, Qt.RightButton)
        menuOpens("m" + data.row)
        if (data.end === "copy") {
            mouseClick(menuEntry("Copy text"))
            tryVerify(() => !win.messageMenu.visible)
            compare(win.messageMenu.clipboard.text, "Message " + data.row)
        } else {
            closeMenu()
        }
        if (data.from === "composer") {
            verify(composerField().activeFocus, String(win.activeFocusItem))
            compare(ringedRows(), [])
            return
        }
        enterDoesNothing()
    }

    function test_reply_answers_the_clicked_message() {
        clickText(3, Qt.RightButton)
        menuOpens("m3")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(win.replyId, "m3")
    }

    function test_text_can_still_be_selected() {
        const text = textOf(3)
        mousePress(text, 1, 8)
        mouseMove(text, text.width / 2, 8)
        mouseMove(text, text.width - 1, 8)
        mouseRelease(text, text.width - 1, 8)
        compare(text.selectedText, "Message 3")
        verify(text.activeFocus, "for Ctrl+C")
        compare(ringedRows(), [])
    }

    // A click far up must not move the view or the keys to the newest message.
    function test_a_click_after_scrolling_stays_there() {
        composerField().forceActiveFocus()
        messages.positionViewAtIndex(20, ListView.Center)
        const at = messages.contentY
        clickText(20, Qt.LeftButton)
        compare(messages.contentY, at)
        keyClick(Qt.Key_Up)
        compare(ringedRows(), [21])
    }

    function test_the_next_conversation_starts_at_its_newest_message() {
        clickText(4, Qt.LeftButton)
        win.messageListModel.loading = true
        win.messageListModel.loading = false
        composerField().forceActiveFocus()
        messages.forceActiveFocus(Qt.TabFocusReason)
        compare(ringedRows(), [0])
    }

    // Without loading anything, so the rows are there at once.
    function test_a_conversation_in_memory_starts_at_its_newest_message() {
        clickText(4, Qt.LeftButton)
        win.openConversation("c1", "Person 1")
        win.messageListModel.modelReset()
        wait(100)
        compare(messages.currentIndex, 0)
        compare(ringedRows(), [])
        composerField().forceActiveFocus()
        messages.forceActiveFocus(Qt.TabFocusReason)
        compare(ringedRows(), [0])
    }

    function test_another_conversation_has_no_ring_until_a_key() {
        messages.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Up)
        compare(ringedRows(), [1])
        win.openConversation("c1", "Person 1")
        messages.forceActiveFocus()
        compare(ringedRows(), [])
        keyClick(Qt.Key_Up)
        compare(ringedRows(), [1])
    }

    function test_opening_something_marks_nothing_data() {
        const url = Qt.resolvedUrl("files/wide.png").toString()
        const photo = { is_media: true, body: "", media_url: url, media_width: 200, media_height: 100 }
        return [
            { tag: "picture", is: photo, target: item => item.mediaState !== undefined },
            { tag: "picture to fetch", is: Object.assign({}, photo, { media_url: "", media_state: "offered", mime_type: "video/mp4" }),
                target: item => item.mediaState !== undefined },
            // Not a web address, so that no browser opens.
            { tag: "link card", is: { link_url: "nowhere", link_title: "Title", link_host: "a.example" }, target: item => item.host === "a.example" }
        ]
    }

    function test_opening_something_marks_nothing(data) {
        win.messageListModel.set(2, Object.assign(message(2), data.is))
        messages.forceActiveFocus(Qt.TabFocusReason)
        compare(ringedRows(), [0])
        wait(100)
        const target = find(messages.itemAtIndex(2), data.target)
        mouseClick(target, target.width / 2, 20)
        if (data.tag === "picture") {
            tryVerify(() => win.mediaViewer.opened)
            keyClick(Qt.Key_Escape)
            tryVerify(() => !win.mediaViewer.visible)
        }
        enterDoesNothing()
    }

    function test_the_conversation_list_can_be_dragged_wider_and_narrower() {
        const page = win.pageStack.get(0)
        const handle = find(page, item => item.grip !== undefined)
        verify(handle.visible)
        compare(handle.cursorShape, Qt.SplitHCursor)
        const drag = by => {
            const at = handle.mapToItem(win.contentItem, 3, handle.height / 2)
            mousePress(win.contentItem, at.x, at.y)
            for (let i = 1; i <= 10; i++) {
                mouseMove(win.contentItem, at.x + by * i / 10, at.y)
            }
            mouseRelease(win.contentItem, at.x + by, at.y)
            wait(50)
        }
        const start = page.width
        const other = win.pageStack.get(1)
        drag(40)
        compare(page.width, start + 40)
        compare(other.mapToItem(win.contentItem, 0, 0).x, start + 40)
        compare(other.width, win.width - start - 40)
        drag(-60)
        compare(page.width, start - 20)
        drag(500)
        compare(page.width, page.Kirigami.ColumnView.maximumWidth)
        drag(-600)
        compare(page.width, page.Kirigami.ColumnView.minimumWidth)

        win.width = 400
        tryVerify(() => !handle.visible)
    }
}
