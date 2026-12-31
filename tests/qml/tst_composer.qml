import QtQuick
import QtTest
import QtQuick.Controls

// The bar, the drawer and the GIF search, in the real window.
TestCase {
    id: test
    name: "Composer"

    property var win
    property var composer
    property var field
    property var gifs
    property var home

    function init() {
        const component = Qt.createComponent("../../src/qml/Main.qml")
        compare(component.errorString(), "")
        win = component.createObject(null)
        verify(win)
        win.appState.logged_in = true
        win.visible = true
        win.requestActivate()
        // Key presses go to the window this is in.
        home = parent
        parent = win.contentItem
        win.openConversation("a", "Ann")
        composer = find(win.pageStack, item => item.emojiRequested !== undefined)
        field = find(composer, item => item.placeholderText === "Type a message…")
        gifs = composer.gifs
        waitForRendering(win.contentItem)
        tryVerify(() => win.active)
        composer.focusField()
        tryVerify(() => field.activeFocus)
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

    function button(text) {
        return find(composer, item => item.text === text && item.clicked !== undefined)
    }

    // A real click, once the drawer has stopped moving
    function click(text) {
        tryVerify(() => button(text))
        const target = button(text)
        const spot = () => target.mapToItem(win.contentItem, target.width / 2, target.height / 2)
        let before = null
        tryVerify(() => {
            const now = spot()
            const still = before !== null && before.x === now.x && before.y === now.y && target.width > 0
            before = now
            return still
        })
        wait(60)
        mouseClick(win.contentItem, spot().x, spot().y)
    }

    function openGifs() {
        click("Add a file or GIF")
        click("GIF")
        tryVerify(() => search() && search().activeFocus)
        return search()
    }

    function search() {
        return find(composer, item => item.placeholderText === "Search KLIPY")
    }

    function test_everything_is_inside_one_bar_that_grows() {
        const bar = find(composer, item => item.buttonSize !== undefined)
        const edges = ["Add a file or GIF", "Emoji", "Send"].map(name => {
            const at = button(name).mapToItem(bar, 0, 0)
            verify(at.x > 0 && at.x + button(name).width < bar.width, name)
            return at.x
        })
        const text = field.mapToItem(bar, 0, 0).x
        verify(edges[0] < text && text < edges[1] && edges[1] < edges[2])
        const before = bar.height
        field.text = "one\ntwo\nthree"
        tryVerify(() => bar.height > before + 10)
        field.text = "line\n".repeat(60)
        waitForRendering(win.contentItem)
        verify(bar.height < win.height / 2, "leaves room for the messages")
        field.text = ""
        tryCompare(bar, "height", before)
    }

    function test_enter_sends_and_shift_enter_does_not_data() {
        return [{ tag: "Return", key: Qt.Key_Return }, { tag: "number pad", key: Qt.Key_Enter }]
    }

    function test_enter_sends_and_shift_enter_does_not(data) {
        field.text = "hello"
        field.cursorPosition = 5
        keyClick(data.key, Qt.ShiftModifier)
        compare(field.text, "hello\n")
        compare(win.messageListModel.sent, [])
        keyClick(data.key)
        compare(win.messageListModel.sent, ["hello"])
        verify(!button("Send").enabled)
    }

    function test_escape_closes_the_drawer_before_the_reply() {
        win.replyTo("m1", "Ann", "lunch?")
        click("Add a file or GIF")
        keyClick(Qt.Key_Escape)
        compare(win.replyId, "m1")
        tryVerify(() => !button("GIF"))
        verify(field.activeFocus)
        keyClick(Qt.Key_Escape)
        compare(win.replyId, "")
    }

    function test_emoji_go_in_at_the_cursor_and_count_as_used() {
        win.emojiStore.recent = ""
        field.text = "ab XX"
        field.select(3, 5)
        click("Emoji")
        const overlay = win.contentItem.Overlay.overlay
        const emoji = find(overlay, item => item.placeholderText === "Search emoji…")
        for (const name of ["crab", "coffee"]) {
            emoji.text = name
            find(overlay, item => item.chooseFirst !== undefined).chooseFirst()
        }
        compare(field.text, "ab 🦀" + win.emojiStore.split(win.emojiStore.recent)[0])
        compare(win.emojiStore.split(win.emojiStore.recent).length, 2)
        verify(emoji.visible, "stays open for more")
        compare(win.outgoingText, field.text)
    }

    function test_the_emoji_button_with_the_mouse_data() {
        return [{ tag: "one click", twice: false }, { tag: "double click", twice: true }]
    }

    function test_the_emoji_button_with_the_mouse(data) {
        field.text = "hi "
        field.cursorPosition = 3
        const overlay = win.contentItem.Overlay.overlay
        const emoji = () => find(overlay, item => item.placeholderText === "Search emoji…")
        mouseClick(button("Emoji"))
        if (data.twice) {
            wait(100)
            mouseClick(button("Emoji"))
        }
        wait(Application.styleHints.mouseDoubleClickInterval + 200)
        verify(emoji().activeFocus)
        for (const letter of "crab") {
            keyClick(letter)
        }
        keyClick(Qt.Key_Return)
        // Outside, and on the button that opened it
        mouseClick(button("Emoji"))
        tryVerify(() => !emoji())
        verify(field.activeFocus)
        keyClick("x")
        compare(field.text, "hi 🦀x")
    }

    function test_the_drawer_with_the_mouse_and_keyboard() {
        mouseClick(button("Add a file or GIF"))
        tryVerify(() => button("GIF"))
        wait(300)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Space)
        tryVerify(() => search() && search().activeFocus)
        keyClick(Qt.Key_Escape)
        tryVerify(() => !search())
        verify(field.activeFocus)
        compare(gifs.calls, ["open", "close"])
    }

    function test_typing_works_after_the_file_dialog_data() {
        return [{ tag: "cancel", accept: false }, { tag: "choose", accept: true }]
    }

    function test_typing_works_after_the_file_dialog(data) {
        const dialog = Array.from(win.contentData).find(item => item.nameFilters !== undefined)
        click("Add a file or GIF")
        click("File")
        tryVerify(() => dialog.visible)
        wait(300)
        if (data.accept) {
            // Qt's own dialog takes the file from its list only, so the file comes separately.
            dialog.accept()
            dialog.stage("file:///wide.png")
        } else {
            dialog.reject()
        }
        tryVerify(() => !dialog.visible)
        win.requestActivate()
        tryVerify(() => win.active)
        wait(300)
        verify(field.activeFocus)
        keyClick("a")
        keyClick(Qt.Key_Space)
        keyClick("b")
        compare(field.text, "a b")
        verify(!dialog.visible)
        compare(win.stagedAttachments.count, data.accept ? 1 : 0)
    }

    function test_previews_stop_while_the_window_is_hidden() {
        const text = openGifs()
        text.text = "cat"
        keyClick(Qt.Key_Return)
        gifs.found(JSON.stringify(["One"]))
        gifs.preview_ready(0, Qt.resolvedUrl("files/moving.gif"))
        const picture = () => find(composer, item => item.playing !== undefined)
        tryVerify(() => picture() !== null)
        tryVerify(() => picture().currentFrame > 0, 5000)
        const animation = picture()
        const moves = () => {
            wait(100)
            const before = animation.currentFrame
            for (let i = 0; i < 20; i++) {
                wait(20)
                if (animation.currentFrame !== before) {
                    return true
                }
            }
            return false
        }
        verify(moves())
        win.showMinimized()
        verify(!moves(), "minimized")
        win.showNormal()
        verify(moves())
        win.hide()
        verify(!moves(), "in the tray")
        win.show()
        verify(moves())
    }

    function test_a_chosen_gif_waits_with_the_message() {
        openGifs()
        compare(gifs.calls, ["open"], "searches nothing by itself")
        gifs.chosen("file:///cat.gif")
        compare(win.stagedAttachments.get(0).fileUrl, "file:///cat.gif")
        tryVerify(() => !search())
        field.text = "look"
        click("Send")
        compare(win.messageListModel.sent, ["file:///cat.gif|look"])
        verify(gifs.calls.includes("close"))
    }

    function test_only_typing_starts_a_search_and_not_for_each_letter() {
        const text = openGifs()
        for (const part of ["c", "ca", "cat"]) {
            text.text = part
            wait(50)
        }
        compare(gifs.calls, ["open"])
        tryVerify(() => gifs.calls.length === 2)
        compare(gifs.calls[1], "search cat")
        text.text = "cat "
        keyClick(Qt.Key_Return)
        compare(gifs.calls.length, 2, "not the same again")
        text.text = ""
        keyClick(Qt.Key_Return)
        compare(gifs.calls[2], "stop")
    }

    function test_results_show_and_can_be_chosen() {
        const text = openGifs()
        text.text = "cat"
        keyClick(Qt.Key_Return)
        gifs.found(JSON.stringify(["<b>One</b>", "Two"]))
        gifs.preview_ready(1, "")
        const cell = title => find(composer, item => item.title === title && item.failed !== undefined)
        tryVerify(() => cell("Two"))
        verify(cell("Two").failed && !cell("<b>One</b>").failed)
        tryVerify(() => gifs.calls.includes("more"), 1000, "two do not fill the view")
        mouseClick(cell("<b>One</b>"))
        compare(gifs.calls[gifs.calls.length - 1], "choose 0")
    }

    function test_without_a_key_it_asks_for_one() {
        gifs.key_state = "missing"
        click("Add a file or GIF")
        click("GIF")
        let key
        tryVerify(() => key = find(composer, item => item.placeholderText === "KLIPY key"))
        verify(!search())
        compare(key.echoMode, TextInput.Password)
        key.text = "abc"
        click("Save")
        compare(gifs.calls, ["open", "save abc"])
        gifs.key_state = "saved"
        gifs.key_changed()
        tryVerify(() => search())
    }

    function test_the_key_can_be_removed() {
        openGifs()
        click("KLIPY key")
        click("Remove key")
        compare(gifs.calls, ["open", "remove"])
    }

    function test_a_problem_shows_as_plain_text() {
        openGifs()
        gifs.key_state = "unknown"
        gifs.problem = "The keyring did not work: <img src=x>."
        tryVerify(() => find(composer, item => item.text === "The keyring did not work: <img src=x>." && item.textFormat === Text.PlainText))
        verify(!search())
    }

    function test_another_conversation_closes_the_gif_search() {
        openGifs()
        win.openConversation("b", "Bob")
        tryVerify(() => gifs.calls.includes("close"))
    }
}
