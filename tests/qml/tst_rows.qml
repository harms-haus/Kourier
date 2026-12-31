import QtQuick
import QtTest
import QtQuick.Templates as T

// What belongs to a message, around its bubble: the circle that says how far it got, the reactions,
// and what shows under the pointer.
WindowCase {
    name: "Rows"

    readonly property string longText: "A longer message that needs more than one line in a narrow window. ".repeat(3)
    readonly property var many: ["👍", "❤️", "😂", "😮", "😢", "😡", "🎉", "🔥", "👏", "🙏"]

    function reactions(emoji, mine) {
        return JSON.stringify(emoji.map((e, i) => ({ emoji: e, names: i % 2 ? ["Bob", "Ann"] : ["You"], mine: mine && i === 0,
            is_picture: false })))
    }

    // Message 2, in a window of this width
    function show(width, extra) {
        win.width = width
        tryVerify(() => win.pageStack.wideMode === (width > 1000))
        win.pageStack.currentIndex = 1
        win.messageListModel.set(2, Object.assign(message(2), extra))
        wait(width > 1000 ? 50 : 300)
        messages.scrollToLatestMessage()
        waitForPolish(win)
        return messages.itemAtIndex(2)
    }

    function part(item, matches) {
        return find(item, child => child.visible && matches(child))
    }
    function bubbleOf(item) {
        return part(item, child => child.textBelowMedia !== undefined)
    }
    function markOf(item) {
        return part(item, child => child.delivery !== undefined)
    }
    function reactionsOf(item) {
        return part(item, child => child.canReact !== undefined)
    }
    function button(item, text) {
        return part(item, child => child.text === text && child.clicked !== undefined)
    }
    function timeOf(item) {
        return part(item, child => child.text === "12:04" && child.textFormat !== undefined)
    }
    function area(item) {
        return item.mapToItem(win.contentItem, Qt.rect(0, 0, item.width, item.height))
    }
    function apart(a, b) {
        return a.right <= b.left + 0.01 || b.right <= a.left + 0.01 || a.bottom <= b.top + 0.01 || b.bottom <= a.top + 0.01
    }

    function test_a_circle_says_how_far_a_message_got_data() {
        return [
            { tag: "sending", status: "sending", name: "Sending" },
            { tag: "sent", status: "sent", name: "Sent" },
            { tag: "delivered", status: "received", name: "Delivered" },
            { tag: "read", status: "read", name: "Read" }
        ]
    }

    function test_a_circle_says_how_far_a_message_got(data) {
        const item = show(1100, { from_me: true, status: data.status })
        compare(markOf(item), null, "only where the model wants it")
        win.messageListModel.setProperty(2, "shows_status", true)
        waitForPolish(win)
        const mark = markOf(item)
        verify(mark)
        compare(mark.Accessible.name, data.name)
        const [circle, bubble] = [area(mark), area(bubbleOf(item))]
        verify(circle.top < bubble.bottom && circle.bottom > bubble.bottom, "on the lower edge")
        verify(circle.right <= bubble.right && circle.right > bubble.right - 20, "at the right")
        verify(circle.height <= 20)
        mouseMove(mark, mark.width / 2, mark.height / 2)
        tryVerify(() => find(win.contentItem.T.Overlay.overlay, child => child.text === data.name && child.textFormat === Text.PlainText) !== null)
    }

    function test_a_failed_message_has_words_and_no_circle() {
        const item = show(1100, { from_me: true, status: "failed", shows_status: true })
        compare(markOf(item), null)
        verify(part(item, child => child.text === "Failed to send"))
    }

    function test_reactions_have_no_surface_and_are_larger() {
        const item = show(1100, { reactions: reactions(many.slice(0, 2), true) })
        const row = reactionsOf(item)
        const emoji = part(row, child => child.text === "👍")
        fuzzyCompare(emoji.font.pointSize, win.theme.captionFont.pointSize * 1.5, 0.1)
        compare(find(row, child => child.border !== undefined && child.radius !== undefined), null)
        const count = part(row, child => child.text === "2")
        compare(count.color, win.theme.colors.text)
        verify(area(count).top >= area(bubbleOf(item)).bottom - 1, "not on the bubble, which has another color")
        // Whose they are
        compare(part(row, child => child.modelData?.emoji === "👍").Accessible.name, "👍 You")
    }

    function test_nothing_overlaps_data() {
        const all = []
        for (const width of [360, 1100]) {
            for (const mine of [true, false]) {
                for (const body of ["Ok", longText]) {
                    for (const count of [1, 10]) {
                        all.push({ tag: `${width}, ${mine ? "mine" : "theirs"}, ${body.length > 9 ? "long" : "short"}, ${count}`,
                            width: width, mine: mine, body: body, count: count })
                    }
                }
            }
        }
        return all
    }

    function test_nothing_overlaps(data) {
        const item = show(data.width, { from_me: data.mine, body: data.body, shows_status: data.mine,
            reactions: reactions(many.slice(0, data.count), true) })
        const before = JSON.stringify([bubbleOf(item), reactionsOf(item), item].map(area).concat(messages.contentHeight))
        const bubble = bubbleOf(item)
        mouseMove(bubble, bubble.width / 2, bubble.height / 2)
        tryVerify(() => button(item, "React"))
        waitForPolish(win)
        const time = timeOf(item)
        verify(time)
        compare(JSON.stringify([bubbleOf(item), reactionsOf(item), item].map(area).concat(messages.contentHeight)), before,
            "nothing moves under the pointer")

        const box = area(bubble)
        const buttons = [area(button(item, "React")), area(button(item, "Reply"))]
        const at = area(time)
        if (data.mine) {
            verify(at.right <= box.left && buttons.every(b => b.right <= box.left), "left of mine")
        } else {
            verify(at.left >= box.right && buttons.every(b => b.left >= box.right), "right of theirs")
        }
        verify(buttons.every(b => apart(b, at)))
        verify(buttons.concat(at).every(b => apart(b, area(reactionsOf(item)))), "nothing on the reactions")
        if (data.width > 1000 || data.body === "Ok") {
            // On the inner side of the buttons, in one row with them
            verify(buttons.every(b => data.mine ? at.right <= b.left : at.left >= b.right))
            verify(Math.abs(at.top + at.height / 2 - buttons[0].top - buttons[0].height / 2) <= 1)
        }
        const inside = area(messages)
        const pieces = [box, at, area(reactionsOf(item))].concat(buttons)
        if (data.mine) {
            const mark = area(markOf(item))
            const cells = many.slice(0, data.count).map(e => area(part(reactionsOf(item), child => child.modelData?.emoji === e)))
            verify(cells.every(cell => apart(cell, mark)), "the circle is free")
            verify(cells.some(cell => cell.top < mark.bottom && cell.bottom > mark.top), "and in the same row")
            verify(mark.left >= area(reactionsOf(item)).right - 0.01)
            pieces.push(mark)
        }
        verify(pieces.every(piece => piece.left >= inside.left && piece.right <= inside.right), "all in the window")
    }

    function test_the_buttons_can_be_reached_data() {
        const all = []
        for (const width of [360, 450, 550, 1100]) {
            for (const mine of [true, false]) {
                for (const count of [0, 1, 10]) {
                    all.push({ tag: `${width}, ${mine ? "mine" : "theirs"}, ${count}`, width: width, mine: mine, count: count })
                }
            }
        }
        return all
    }

    // On the newest message, which ends at the edge of the list, from a short line to more than one.
    function test_the_buttons_can_be_reached(data) {
        show(data.width, {})
        let stacked = 0
        for (let length = 2; length < 70; length += data.width > 1000 ? 22 : 3) {
            win.messageListModel.set(0, Object.assign(message(0), { from_me: data.mine, shows_status: data.mine,
                body: "Some words in one line, ".repeat(3).slice(0, length),
                reactions: data.count > 0 ? reactions(many.slice(0, data.count), true) : "" }))
            waitForPolish(win)
            messages.scrollToLatestMessage()
            waitForPolish(win)
            const item = messages.itemAtIndex(0)
            const bubble = bubbleOf(item)
            mouseMove(bubble, 8, bubble.height / 2)
            tryVerify(() => button(item, "React"))
            waitForPolish(win)
            const [list, react, time] = [area(messages), area(button(item, "React")), area(timeOf(item))]
            const row = `${length} letters`
            stacked += time.top >= react.bottom - 1 ? 1 : 0
            verify(time.bottom <= list.bottom + 0.01 && react.bottom <= list.bottom + 0.01, row + " cut at the bottom")
            verify(area(item).top <= react.top, row + " reaches into the message above")
            for (const text of ["React", "Reply"]) {
                for (const y of [0.5, 1.5, 7, 28]) {
                    const target = button(item, text)
                    verify(target, `${row}: gone before ${text} at ${y}`)
                    mouseMove(target, target.width / 2, Math.min(y, target.height - 0.5))
                    wait(0)
                    verify(button(item, text)?.hovered, `${row}: ${text} at ${y}`)
                }
            }
        }
        if (data.width === 360) {
            verify(stacked > 0, "the narrow case is in here")
        }
    }

    function test_the_time_of_a_message_without_buttons() {
        const item = show(360, { from_me: true, body: longText, transport_type: 1 })
        const bubble = bubbleOf(item)
        mouseMove(bubble, 20, 20)
        tryVerify(() => part(item, child => child.text === "12:04 · SMS"))
        compare(button(item, "React"), null)
        const label = area(part(item, child => child.text === "12:04 · SMS"))
        verify(label.left >= area(messages).left && label.right <= area(bubble).left)
    }

    function test_the_keyboard_brings_the_time_but_no_buttons() {
        const item = show(1100, {})
        messages.forceActiveFocus(Qt.TabFocusReason)
        mouseMove(win.contentItem, 5, 5)
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Up)
        verify(item.current)
        tryVerify(() => timeOf(item))
        compare(button(item, "React"), null)
    }
}
