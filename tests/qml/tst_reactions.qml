import QtQuick
import QtTest
import QtQuick.Controls
import "../../src/qml/emoji.js" as Emoji

// The reaction bar and the full picker, in the real window.
TestCase {
    id: test
    name: "Reactions"

    property var win
    property var home
    property var store

    function init() {
        const component = Qt.createComponent("../../src/qml/Main.qml")
        compare(component.errorString(), "")
        win = component.createObject(null)
        verify(win)
        store = win.emojiStore
        win.appState.logged_in = true
        win.visible = true
        win.requestActivate()
        win.openConversation("a", "Ann")
        addMessages(["1", "2", "3"])
        win.messageListModel.reacted = []
        store.bar = store.defaultBar
        store.recent = "🦀 ☕"
        // Clicks and keys go to the window this is in.
        home = parent
        parent = win.contentItem
        tryVerify(() => win.active)
        waitForRendering(win.contentItem)
    }

    // Every other one is ours.
    function addMessages(ids, extra) {
        for (const id of ids) {
            win.messageListModel.append(Object.assign({
                message_id: id, body: "Message " + id, from_me: Number(id) % 2 === 1, sender_name: "Ann", sender_colour: "",
                avatar_url: "", shows_sender: false, is_media: false, is_info: false, is_local: false,
                is_start_of_day: false, media_url: "", media_state: "ready", thumbnail_url: "", mime_type: "",
                media_width: 0, media_height: 0, transport_type: 4, section_date: "Today", time: "12:04",
                status: "received", reply_to: "", reply_name: "", reply_text: "", link_url: "", link_host: "",
                link_title: "", link_text: "", link_image: "", reactions: "", group_place: "alone", shows_status: false
            }, extra))
        }
    }

    function cleanup() {
        parent = home
        win.actuallyQuit = true
        win.destroy()
    }

    function find(item, matches) {
        if (item.visible !== false && matches(item)) {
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

    function overlay() {
        return win.contentItem.Overlay.overlay
    }

    function search() {
        return find(overlay(), item => item.placeholderText === "Search emoji…")
    }

    function named(name) {
        return find(overlay(), item => item.name === name && item.clicked !== undefined)
    }

    function openBar(id) {
        const message = find(win.pageStack, item => item.message_id === (id || "2"))
        mouseClick(reactButton(message))
        tryVerify(() => win.reactionBar.opened)
        return win.reactionBar
    }

    function bubble(message) {
        return find(message, item => item.textBelowMedia !== undefined)
    }

    // It is only there while the pointer is on the message.
    function reactButton(message) {
        const box = bubble(message)
        const at = box.mapToItem(win.contentItem, box.width / 2, box.height / 2)
        mouseMove(win.contentItem, at.x, at.y)
        let button = null
        tryVerify(() => button = find(message, item => item.text === "React" && item.clicked !== undefined))
        waitForRendering(win.contentItem) // Then it has its place.
        return button
    }

    // Past the moment in which clicks do not count
    function settle() {
        wait(Application.styleHints.mouseDoubleClickInterval + 200)
    }

    function test_typing_works_after_the_plus() {
        openBar()
        mouseClick(named("More emoji"))
        tryVerify(() => search())
        settle()
        verify(search().activeFocus)
        for (const letter of "crab") {
            keyClick(letter)
        }
        compare(search().text, "crab")
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.reacted, ["🦀"])
        compare(store.recent, "🦀 ☕")
        tryVerify(() => !search())
    }

    function test_escape_closes_the_picker() {
        openBar()
        mouseClick(named("More emoji"))
        settle()
        keyClick(Qt.Key_Escape)
        tryVerify(() => !search())
        compare(win.messageListModel.reacted, [])
    }

    function test_the_keyboard_alone_works() {
        const bar = openBar()
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.reacted, ["❤️"])
        verify(!bar.visible)
        openBar()
        for (let i = 0; i < 7; i++) {
            keyClick(Qt.Key_Right)
        }
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Return) // Held a bit too long
        tryVerify(() => search() && search().activeFocus)
        compare(win.messageListModel.reacted.length, 1)
    }

    function test_the_menu_gives_the_bar_the_keyboard() {
        const message = find(win.pageStack, item => item.message_id === "2")
        mouseClick(bubble(message), 20, 5, Qt.RightButton)
        const entry = () => find(overlay(), item => item.text === "React…")
        tryVerify(entry)
        settle()
        mouseClick(entry())
        tryVerify(() => win.reactionBar.opened)
        settle()
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.reacted, ["❤️"])
    }

    function test_a_double_click_on_plus_sends_nothing_data() {
        return [0, 100, 180, 300, 390].map(gap => ({ tag: gap + " ms", gap: gap }))
    }

    function test_a_double_click_on_plus_sends_nothing(data) {
        openBar()
        const plus = named("More emoji")
        const at = plus.mapToItem(test.parent, plus.width / 2, plus.height / 2)
        mouseClick(test.parent, at.x, at.y)
        wait(data.gap)
        mouseClick(test.parent, at.x, at.y)
        compare(win.messageListModel.reacted, [])
        settle()
        verify(search())
        mouseClick(named("crab"))
        compare(win.messageListModel.reacted, ["🦀"], "later clicks count")
    }

    function test_a_double_click_on_an_emoji_reacts_once() {
        openBar()
        mouseClick(named("More emoji"))
        settle()
        mouseDoubleClickSequence(named("crab"))
        compare(win.messageListModel.reacted, ["🦀"])
    }

    function bounds(item) {
        return item.mapToItem(overlay(), 0, 0, item.width, item.height)
    }

    // The bar with its frame
    function outline(bar) {
        return bounds(bar.contentItem.parent)
    }

    // How far apart two areas are. 0 when they touch, negative when they overlap.
    function gap(a, b) {
        return Math.max(a.left - b.right, b.left - a.right, a.top - b.bottom, b.top - a.bottom)
    }

    // With a real click on the button or on the entry in the menu, and one more on the same spot
    function doubleClickReact(message, menu) {
        let target
        if (menu) {
            const box = bubble(message)
            mouseClick(box, box.width / 2, box.height / 2, Qt.RightButton)
            tryVerify(() => win.messageMenu.opened)
            // The entries get their places with the next frame.
            waitForPolish(win)
            target = find(overlay(), item => item.text === "React…")
        } else {
            target = reactButton(message)
        }
        const at = bounds(target)
        const spot = Qt.point(Math.round(at.left + at.width / 2), Math.round(at.top + at.height / 2))
        mouseClick(overlay(), spot.x, spot.y)
        const bar = win.reactionBar
        verify(bar.visible)
        const shown = outline(bar)
        verify(shown.left >= 0 && shown.right <= overlay().width && shown.top >= 0 && shown.bottom <= overlay().height, "inside the window")
        const near = Application.styleHints.startDragDistance
        const distance = gap(shown, menu ? Qt.rect(spot.x, spot.y, 0, 0) : at)
        verify(menu ? distance > 0 && distance <= near + 1 : Math.abs(distance) < 1, "touches what was clicked: " + distance)
        wait(40)
        mouseClick(overlay(), spot.x, spot.y)
        wait(20)
        return bar.visible
    }

    function test_a_double_click_on_react_sends_nothing_data() {
        const bodies = {
            short: { body: "Hi" },
            long: { body: "A long message.\n".repeat(12) },
            link: { body: "https://example.org/", link_url: "https://example.org/", link_host: "example.org", link_title: "A page",
                link_text: "What it says about itself", link_image: String(Qt.resolvedUrl("files/large.png")) },
            photo: { body: "", is_media: true, media_url: String(Qt.resolvedUrl("files/large.png")), mime_type: "image/png",
                media_width: 900, media_height: 1200 }
        }
        const data = []
        for (const size of [[760, 630], [760, 360], [0, 360]]) {
            for (const menu of [false, true]) {
                for (const kind in bodies) {
                    data.push({ tag: `${size.join("x")}, ${menu ? "menu" : "button"}, ${kind}`, size: size, menu: menu, message: bodies[kind] })
                }
            }
        }
        return data
    }

    function test_a_double_click_on_react_sends_nothing(data) {
        win.width = data.size[0] || win.minimumWidth
        win.height = data.size[1]
        win.messageListModel.clear()
        addMessages(Array.from({ length: 16 }, (_, i) => String(i)), data.message)
        waitForRendering(win.contentItem)
        const area = find(win.pageStack, item => item.indexAt !== undefined && item.model === win.messageListModel)
        const visibleOnes = () => Array.from({ length: 16 }, (_, i) => find(area, item => item.message_id === String(i)))
            .filter(message => {
                const box = message && bubble(message)
                const y = box ? box.mapToItem(area, 0, box.height / 2).y : -1
                return y > 0 && y < area.height
            })
        wait(200) // The list goes to the newest message in a few steps.
        verify(visibleOnes().length > 0)
        for (const count of [7, 16, 24, 40, 64]) {
            store.bar = [].concat(...Emoji.groups().map(g => g.emoji)).slice(0, count).map(e => e.emoji).join(" ")
            const shown = visibleOnes()
            const last = shown.length - 1
            const tried = data.menu ? new Set([shown[0], shown[last >> 1], shown[last]]) : shown
            for (const message of tried) {
                const where = `${count} emoji, message ${message.message_id}`
                verify(doubleClickReact(message, data.menu), where + ": stays open")
                compare(win.messageListModel.reacted, [], where)
                keyClick(Qt.Key_Escape)
                tryVerify(() => !win.reactionBar.visible)
            }
        }
    }

    // To the right of the button for what we received, to the left for what we sent, at its height
    function test_the_bar_opens_beside_the_button_data() {
        return [{ tag: "received", id: "0" }, { tag: "sent", id: "1" }]
    }

    function test_the_bar_opens_beside_the_button(data) {
        win.width = 1100
        win.messageListModel.clear()
        addMessages([data.id], { body: "", is_media: true, media_url: String(Qt.resolvedUrl("files/large.png")), mime_type: "image/png",
            media_width: 900, media_height: 1200 })
        tryVerify(() => find(win.pageStack, item => item.message_id === data.id))
        waitForRendering(win.contentItem)
        const bar = openBar(data.id)
        const button = bounds(find(win.pageStack, item => item.text === "React"))
        const shown = outline(bar)
        verify(Math.abs(data.id === "1" ? shown.right - button.left : shown.left - button.right) < 1)
        verify(Math.abs(shown.top + shown.height / 2 - button.top - button.height / 2) <= 1)
        mouseClick(named("More emoji"))
        tryVerify(() => search())
        const picker = outline(win.reactionBar.fullPicker)
        verify(gap(picker, shown) < 0, "the full list opens over the bar")
    }

    function test_a_removed_message_closes_its_picker() {
        openBar()
        win.messageListModel.remove(1)
        tryVerify(() => !win.reactionBar.visible)
        openBar("3")
        mouseClick(named("More emoji"))
        tryVerify(() => search())
        win.messageListModel.remove(1)
        tryVerify(() => !search())
    }

    function test_taking_a_reaction_back_is_no_use() {
        win.messageListModel.addsReaction = false
        win.react("2", "👍")
        compare(store.recent, "🦀 ☕")
        win.messageListModel.addsReaction = true
        win.react("2", "👍")
        compare(store.recent, "👍 🦀 ☕")
    }

    // Columns and rows, and where "+" is
    function test_the_bar_wraps_after_eight_data() {
        return [
            { tag: "0", columns: 1, rows: 1, plus: [0, 0] },
            { tag: "7", columns: 8, rows: 1, plus: [7, 0] },
            { tag: "8", columns: 9, rows: 1, plus: [8, 0] },
            { tag: "9", columns: 8, rows: 2, plus: [1, 1] },
            { tag: "16", columns: 9, rows: 2, plus: [8, 1] },
            { tag: "17", columns: 8, rows: 3, plus: [1, 2] },
            { tag: "168", columns: 9, rows: 5, plus: [8, 4] }
        ]
    }

    function test_the_bar_wraps_after_eight(data) {
        win.height = 700
        store.bar = [].concat(...Emoji.groups().map(g => g.emoji)).slice(0, Number(data.tag)).map(e => e.emoji).join(" ")
        const content = openBar().contentItem
        compare([content.implicitWidth / content.cell, content.implicitHeight / content.cell], [data.columns, data.rows])
        const plus = named("More emoji")
        compare([plus.x / content.cell, plus.y / content.cell], data.plus)
        mouseClick(plus)
        tryVerify(() => search())
    }

    function test_a_long_bar_stays_in_the_smallest_window() {
        win.width = win.minimumWidth
        win.height = win.minimumHeight
        waitForRendering(win.contentItem)
        const all = [].concat(...Emoji.groups().map(g => g.emoji)).slice(0, 168).map(e => e.emoji)
        store.bar = all.join(" ")
        openBar()
        const plus = named("More emoji")
        const at = plus.mapToItem(overlay(), 0, 0)
        verify(at.y >= 0 && at.y + plus.height <= overlay().height && at.x + plus.width <= overlay().width)
        for (let i = 0; i < 22; i++) {
            keyClick(Qt.Key_Down)
        }
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Return)
        compare(win.messageListModel.reacted, [all[167]], "the last one scrolls into view")
    }
}
