import QtQuick
import QtQuick.Controls as Controls
import QtTest
import "../../src/qml"

// The menu of a text field and its spell checking.
Item {
    id: root
    width: 700
    height: 600

    Theme { id: look }

    Component {
        id: messageField
        MessageField {
            theme: look
            width: 400
            height: 60
        }
    }
    Component {
        id: lineField
        InputField {
            theme: look
            width: 400
        }
    }

    TestCase {
        id: test
        name: "Fields"
        when: windowShown

        function find(item, matches) {
            for (const child of item.children) {
                const found = matches(child) ? child : find(child, matches)
                if (found) {
                    return found
                }
            }
            return null
        }

        // The menus are in the overlay of the window.
        function entry(text) {
            return find(Controls.Overlay.overlay ?? root.Window.contentItem.parent, item => item.text === text && item.hint !== undefined
                && item.visible)
        }

        // On the letter at `at`
        function openMenu(field, at) {
            const letter = field.positionToRectangle(at ?? 0)
            mouseClick(field, letter.x + 1, letter.y + letter.height / 2, Qt.RightButton)
            tryVerify(() => entry("Select all") !== null)
        }

        function choose(text) {
            const item = entry(text)
            verify(item, text)
            verify(item.enabled, text)
            tryVerify(() => item.width > 0 && item.height > 0)
            wait(150) // A menu takes no click while it is opening.
            mouseClick(item)
            tryVerify(() => entry("Select all") === null)
        }

        function test_the_menu_works_on_the_selection_data() {
            return [{ tag: "a message", component: messageField }, { tag: "one line", component: lineField }]
        }

        function test_the_menu_works_on_the_selection(data) {
            const item = createTemporaryObject(data.component, root)
            const field = item.field ?? item
            field.text = "one two"
            field.select(0, 4)
            openMenu(field)
            verify(!entry("Undo") || !entry("Undo").enabled || field.canUndo)
            choose("Cut")
            compare(field.text, "two")
            openMenu(field)
            verify(!entry("Copy").enabled, "nothing is selected")
            choose("Select all")
            compare(field.selectedText, "two")
            openMenu(field)
            choose("Copy")
            field.cursorPosition = field.length
            field.deselect()
            openMenu(field)
            choose("Paste")
            verify(field.text.includes("twotwo"), field.text)
            openMenu(field)
            choose("Undo")
            compare(field.text, "two")
        }

        function test_the_arrow_keys_go_through_the_menu() {
            const field = createTemporaryObject(messageField, root).field
            field.text = "one two"
            field.forceActiveFocus()
            field.selectAll()
            // Only the desktop turns the Menu key into a request for the menu.
            openMenu(field, 2)
            const seen = []
            for (let i = 0; i < 9; i++) {
                keyClick(Qt.Key_Down)
                const lit = find(Controls.Overlay.overlay, item => item.hint !== undefined && item.highlighted)
                verify(lit, "a line that shows is marked")
                verify(lit.visible, lit.text)
                seen.push(lit.text)
                if (lit.text === "Copy") {
                    break
                }
            }
            compare(seen[seen.length - 1], "Copy")
            keyClick(Qt.Key_Return)
            tryVerify(() => entry("Select all") === null)
            verify(field.activeFocus)
            compare(field.selectedText, "one two")
        }

        function test_a_secret_cannot_be_copied() {
            const field = createTemporaryObject(lineField, root, { echoMode: TextInput.Password, text: "secret" })
            field.selectAll()
            openMenu(field)
            compare(entry("Copy"), null)
            compare(entry("Cut"), null)
            verify(entry("Paste"))
        }

        function test_the_placeholder_is_where_the_text_goes() {
            const item = createTemporaryObject(messageField, root)
            const field = item.field
            field.placeholderText = "Type"
            waitForRendering(item)
            compare(item.contentY, 0)
            const hint = find(field, i => i.text === "Type")
            compare(hint.y, field.positionToRectangle(0).y)
        }

        function test_spell_checking_can_be_switched() {
            const item = createTemporaryObject(messageField, root)
            const speller = find(item.field, i => i.checker !== undefined && i.available !== undefined)
            if (!speller) {
                fail("no speller")
            }
            tryVerify(() => speller.status !== Loader.Loading)
            if (!speller.available) {
                skip("KDE's spell checker is not installed.")
            }
            const before = speller.on
            openMenu(item.field)
            choose("Spell check")
            compare(speller.on, !before)
            tryVerify(() => (speller.checker !== null) === !before)
        }

        // Needs a dictionary, for example `XDG_DATA_HOME` with `hunspell/en_US.dic` in it and `LANG=en_US.UTF-8`.
        function test_a_misspelled_word_can_be_corrected() {
            const item = createTemporaryObject(messageField, root)
            const field = item.field
            const speller = find(field, i => i.checker !== undefined && i.available !== undefined)
            tryVerify(() => speller.status !== Loader.Loading)
            if (!speller.available) {
                skip("KDE's spell checker is not installed.")
            }
            speller.on = true
            field.text = "some cofee"
            field.forceActiveFocus()
            wait(700)
            if (!speller.checker.spellCheckerFound || speller.checker.suggestions(7).length === 0) {
                skip("There is no dictionary.")
            }
            openMenu(field, 7)
            choose("coffee")
            compare(field.text, "some coffee")

            field.text = "some cofee"
            field.select(0, 4)
            openMenu(field, 2)
            compare(entry("coffee"), null)
            choose("Copy")
            compare(field.selectedText, "some", "the checker leaves the selection alone")
            openMenu(field, 7)
            choose("coffee")
            compare(field.text, "some coffee")
        }
    }
}
