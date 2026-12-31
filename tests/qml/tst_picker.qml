import QtQuick
import QtTest
import "../../src/qml"
import "../../src/qml/emoji.js" as Emoji

Item {
    id: root
    width: 400
    height: 600

    Component {
        id: storeComponent
        EmojiStore {}
    }
    EmojiStore { id: sharedStore }
    Theme { id: look }
    Component {
        id: pickerComponent
        EmojiPicker {
            anchors.fill: parent
            theme: look
            canEditBar: true
        }
    }
    SignalSpy { id: picked; signalName: "picked" }
    SignalSpy { id: placed; signalName: "xChanged" }

    TestCase {
        name: "Picker"
        when: windowShown

        readonly property var store: sharedStore
        property var picker
        property var list

        function init() {
            store.bar = store.defaultBar
            store.recent = "🦀 ☕"
            store.tone = 0
            picker = createTemporaryObject(pickerComponent, root, { store: store })
            picker.reset()
            list = find(picker, i => i.currentColumn !== undefined)
            waitForRendering(picker)
            picked.target = picker
            picked.clear()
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

        function cell(emoji) {
            return find(list.contentItem, i => i.emoji === emoji && i.clicked !== undefined)
        }

        function field() {
            return find(picker, i => i.placeholderText === "Search emoji…")
        }

        function test_recent_emoji_come_first() {
            compare(picker.rows[0].title, "Most recently used")
            compare(picker.rows[1].emoji.map(e => e.emoji), ["🦀", "☕"])
            compare(picker.rows[2].title, "Smileys & Emotion")
            verify(picker.rows.every(r => r.title !== undefined || r.emoji.length <= 8))
        }

        function test_tabs_scroll_to_their_group_and_follow() {
            compare(picker.tabs.length, 10)
            for (const index of [5, 9, 1]) {
                list.showGroup(index)
                tryCompare(list, "group", index)
            }
            list.positionViewAtEnd()
            tryCompare(list, "group", 9)
        }

        function test_only_visible_rows_exist() {
            verify(picker.rows.length > 200)
            verify(list.contentItem.children.length < 60, list.contentItem.children.length)
        }

        function test_search_and_enter_pick_the_first() {
            field().text = "smile"
            verify(picker.rows.length > 2 && picker.rows.every(r => r.title === undefined))
            field().text = "crab"
            keyClick(Qt.Key_Return)
            compare(picked.signalArguments.map(a => a[0]), ["🦀"])
            field().text = "qqqq"
            compare(picker.rows.length, 0)
            keyClick(Qt.Key_Return)
            compare(picked.count, 1)
        }

        function test_enter_without_a_search_picks_nothing() {
            keyClick(Qt.Key_Return)
            compare(picked.count, 0)
        }

        function test_keyboard() {
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Right)
            keyClick(Qt.Key_Return)
            compare(picked.signalArguments[0][0], "☕")
            keyClick(Qt.Key_Down)
            compare(list.name, "grinning face with big eyes")
            keyClick(Qt.Key_Up)
            keyClick(Qt.Key_Up)
            verify(!list.activeFocus)
            keyClick(Qt.Key_Down)
            keyClick(Qt.Key_C)
            compare(field().text, "c")
        }

        function test_the_skin_tone_applies_to_what_has_one() {
            store.tone = 3
            field().text = "thumbs up"
            keyClick(Qt.Key_Return)
            compare(picked.signalArguments[0][0], "👍🏽")
        }

        function test_editing_the_bar_adds_and_removes() {
            picker.editing = true
            waitForRendering(picker)
            mouseClick(cell("🦀"))
            compare(store.split(store.bar).slice(-1), ["🦀"])
            compare(picked.count, 0)
            verify(cell("🦀").chosen)
            mouseClick(cell("🦀"))
            compare(store.bar, store.defaultBar)
        }

        function editor() {
            picker.editing = true
            waitForRendering(picker)
            return find(picker, i => i.remove !== undefined && i.read !== undefined)
        }

        function chip(editor, emoji) {
            return find(editor, i => i.index !== undefined && i.emoji === emoji)
        }

        function test_dragging_changes_the_order() {
            const e = editor()
            const from = chip(e, "👍")
            const width = from.width, height = from.height
            tryVerify(() => chip(e, "😮").x === from.width * 3)
            const start = from.mapToItem(root, width / 2, height / 2)
            const to = chip(e, "😮").mapToItem(root, width / 2, height / 2)
            mousePress(root, start.x, start.y)
            mouseMove(root, to.x, to.y, -1, Qt.LeftButton)
            mouseRelease(root, to.x, to.y)
            compare(store.bar, "❤️ 😂 😮 👍 😢 😠 👎")
        }

        function test_the_keyboard_changes_the_order_and_removes() {
            const e = editor()
            chip(e, "👍").forceActiveFocus()
            keyClick(Qt.Key_Right, Qt.ControlModifier)
            compare(store.bar, "❤️ 👍 😂 😮 😢 😠 👎")
            verify(chip(e, "👍").activeFocus)
            chip(e, "👎").forceActiveFocus()
            keyClick(Qt.Key_Delete)
            compare(store.bar, "❤️ 👍 😂 😮 😢 😠")
        }

        function test_choices_are_saved() {
            store.bar = "🦀 👍🏽"
            store.noteUsed("❤️")
            store.noteUsed("☕")
            wait(700) // Settings writes with a delay.
            const again = createTemporaryObject(storeComponent, root)
            compare(again.bar, "🦀 👍🏽")
            compare(again.recent, "☕ ❤️ 🦀")
        }

        function test_recent_has_a_limit() {
            for (let i = 0; i < 40; i++) {
                store.noteUsed("e" + i)
            }
            compare(store.split(store.recent).length, store.recentLimit)
            compare(store.split(store.recent)[0], "e39")
        }

        // The list keeps at least two rows, and all controls stay inside.
        function test_the_editor_fits_any_bar_data() {
            const data = []
            for (const count of [8, 9, 64, 1000]) {
                for (const height of [600, 330]) {
                    data.push({ tag: `${count} in ${height}`, count: count, height: height })
                }
            }
            return data
        }

        function test_the_editor_fits_any_bar(data) {
            store.bar = [].concat(...Emoji.groups().map(g => g.emoji)).slice(0, data.count).map(e => e.emoji).join(" ")
            picker.anchors.fill = undefined
            picker.width = 326
            picker.height = data.height
            const e = editor()
            tryVerify(() => chip(e, "😀") !== null)
            waitForRendering(picker)
            const right = item => item.mapToItem(picker, item.width, 0).x
            tryVerify(() => right(chip(e, "😅")) > right(chip(e, "😀")))
            for (const item of [e, chip(e, "🤣"), find(picker, i => i.text === "Done"), field()]) {
                tryVerify(() => right(item) <= picker.width, 5000, String(item))
            }
            verify(list.height >= list.width / 8 * 2, list.height)
            verify(list.mapToItem(picker, 0, list.height).y <= picker.height)
            compare(store.split(store.bar).length, data.count)
        }

        function test_only_a_new_order_slides() {
            const e = editor()
            const last = chip(e, "👎")
            tryVerify(() => last.x > 0 && last.x === last.index * last.width)
            placed.target = last
            placed.clear()
            picker.anchors.fill = undefined
            picker.width = 326
            tryVerify(() => last.width <= 326 / 8 && last.x === last.index * last.width)
            verify(placed.count <= 2, placed.count)
            verify(last.parent.move.enabled)
            e.move(last.index, 0)
            tryCompare(last, "x", 0)
        }

        function test_an_interrupted_drag_changes_nothing() {
            const e = editor()
            tryVerify(() => chip(e, "😮").x > 0)
            const from = chip(e, "👍")
            const start = from.mapToItem(root, from.width / 2, from.height / 2)
            mousePress(root, start.x, start.y)
            mouseMove(root, start.x + from.width * 2, start.y, -1, Qt.LeftButton)
            compare(e.shown()[2], "👍")
            picker.visible = false
            picker.visible = true
            compare(e.shown().join(" "), store.defaultBar)
            mouseRelease(root, start.x, start.y)
            compare(store.bar, store.defaultBar)
        }

        function test_an_emoji_counts_once_whatever_its_form() {
            store.bar = "❤ 👍 ❤️"
            compare(store.split(store.bar), ["❤️", "👍"])
            store.toggleOnBar("❤")
            compare(store.bar, "👍")
            store.recent = "❤ 🦀"
            store.noteUsed("❤️")
            compare(store.recent, "❤️ 🦀")
        }

        function test_a_broken_tone_in_the_file_does_not_count() {
            store.tone = 99
            wait(700)
            compare(createTemporaryObject(storeComponent, root).tone, 0)
        }
    }
}
