import QtQuick
import QtTest
import QtQuick.Controls
import org.kde.kirigami as Kirigami

// Runs the real window on the stand-in models in `stubs`.
TestCase {
    id: test
    name: "Main"

    property var win
    property var field

    Window {
        id: other
        visible: true
    }

    function init() {
        const component = Qt.createComponent("../../src/qml/Main.qml")
        compare(component.errorString(), "")
        win = component.createObject(null)
        verify(win)
        win.appState.logged_in = true
        win.visible = true
        win.openConversation("a", "Ann")
        field = find(win.pageStack, item => item.placeholderText === "Type a message…")
        verify(field)
    }

    function cleanup() {
        win.actuallyQuit = true
        win.destroy()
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

    function type(text) {
        field.insert(field.length, text)
    }

    function test_a_draft_stays_with_its_conversation() {
        type("for Ann")
        win.openConversation("b", "Bob")
        compare(field.text, "")
        type("for Bob")
        win.openConversation("a", "Ann")
        compare(field.text, "for Ann")
        win.doSendMessage()
        compare(win.messageListModel.sent, ["for Ann"])
        win.openConversation("b", "Bob")
        compare(field.text, "for Bob")
        win.openConversation("a", "Ann")
        compare(field.text, "")
    }

    function test_bringing_back_a_draft_sends_no_typing_notice() {
        type("for Ann")
        compare(win.messageListModel.typed, 1)
        win.openConversation("b", "Bob")
        win.openConversation("a", "Ann")
        compare(win.messageListModel.typed, 1)
    }

    function test_logging_out_forgets_drafts() {
        type("secret")
        win.openConversation("b", "Bob")
        win.appState.logged_in = false
        compare(Object.keys(win.drafts).length, 0)
        compare(win.outgoingText, "")
    }

    function test_opening_the_same_conversation_again_keeps_the_text() {
        type("half a thought")
        win.openConversation("a", "Ann")
        compare(field.text, "half a thought")
    }

    function test_messages_are_read_only_while_the_window_is_active() {
        win.requestActivate()
        tryVerify(() => win.active)
        const before = win.messageListModel.markedRead
        win.messageListModel.message_arrived()
        compare(win.messageListModel.markedRead, before + 1)
        // Back to the list in a narrow window
        win.width = win.minimumWidth
        tryVerify(() => !win.pageStack.wideMode)
        win.pageStack.currentIndex = 0
        win.messageListModel.message_arrived()
        compare(win.messageListModel.markedRead, before + 1)
        win.pageStack.currentIndex = 1
        compare(win.messageListModel.markedRead, before + 2)
        other.requestActivate()
        tryVerify(() => !win.active)
        win.messageListModel.message_arrived()
        compare(win.messageListModel.markedRead, before + 2)
    }

    function arrive() {
        win.messageListModel.message_arrived()
        win.conversationList.new_text("a", "Ann", "lunch?")
    }

    // How often a message was marked as read here and on the phone, and how often announced
    function counts() {
        return [win.conversationList.read.length, win.messageListModel.markedRead, win.trayIcon.shown.length]
    }

    function compareSince(before, expected) {
        compare(counts().map((n, i) => n - before[i]), expected)
    }

    function test_messages_stay_unread_while_the_user_is_away() {
        compare(win.userActivity.watched, 5 * 60 * 1000)
        win.requestActivate()
        tryVerify(() => win.viewingConversation)
        let before = counts()
        arrive()
        compareSince(before, [1, 1, 0])

        win.userActivity.away = true
        compare(win.messageListModel.cancelledMarking, 1)
        before = counts()
        arrive()
        win.openConversation("a", "Ann")
        compareSince(before, [0, 0, 1])

        win.userActivity.away = false
        compareSince(before, [1, 1, 1])
    }

    function test_coming_back_to_another_window_leaves_messages_unread() {
        win.requestActivate()
        tryVerify(() => win.viewingConversation)
        win.userActivity.away = true
        const before = counts()
        arrive()
        other.requestActivate()
        tryVerify(() => !win.active)
        win.userActivity.away = false
        compareSince(before, [0, 0, 1])
        win.requestActivate()
        tryVerify(() => win.active)
        compareSince(before, [1, 1, 1])
    }

    function test_another_conversation_starts_at_the_bottom() {
        win.userAtBottom = false
        win.openConversation("b", "Bob")
        verify(win.userAtBottom)
    }

    function test_a_file_that_cannot_be_sent_keeps_the_caption() {
        win.stagedAttachments.append({ fileUrl: "file:///1", thumbUrl: "" })
        win.stagedAttachments.append({ fileUrl: "file:///2", thumbUrl: "" })
        type("look")
        win.messageListModel.acceptFiles = false
        win.doSendMessage()
        compare(field.text, "look")
        compare(win.stagedAttachments.count, 2)
        win.messageListModel.acceptFiles = true
        win.doSendMessage()
        compare(win.messageListModel.sent, ["file:///1|", "file:///2|look"])
        compare(field.text, "")
    }

    function test_a_reply_goes_with_the_next_message_only() {
        win.replyTo("m1", "Ann", "lunch?")
        verify(field.activeFocus || !win.active)
        waitForRendering(win.contentItem)
        const composer = find(win.pageStack, item => item.emojiRequested !== undefined)
        verify(composer.height < win.height / 3, "leaves room for the messages")
        type("yes")
        win.doSendMessage()
        type("noon")
        win.doSendMessage()
        compare(win.messageListModel.replies, ["m1", ""])
    }

    function test_a_reply_does_not_follow_into_another_conversation() {
        win.replyTo("m1", "Ann", "lunch?")
        win.openConversation("b", "Bob")
        compare(win.replyId, "")
    }

    function test_logging_out_forgets_the_search() {
        win.pendingConversationFilter = "ann"
        win.appState.logged_in = false
        compare(win.pendingConversationFilter, "")
    }

    function test_the_colors_change_at_once_and_are_kept() {
        const page = win.pageStack.currentItem
        const choose = name => find(win.menu.contentItem, item => item.text === name && item.click).click()
        verify(Qt.colorEqual(page.background.color, win.theme.google.background))
        verify(Qt.colorEqual(page.Kirigami.Theme.textColor, win.theme.google.text))

        choose("System colors")
        verify(Qt.colorEqual(page.background.color, win.theme.system.background))
        verify(Qt.colorEqual(page.Kirigami.Theme.textColor, win.theme.system.text))
        cleanup()
        wait(50) // The window writes its settings on its way out.
        init()
        compare(win.theme.choice, "system")

        choose("Google dark")
        compare(win.theme.choice, "google")
    }

    function test_only_the_user_leaves_the_newest_message() {
        for (let i = 0; i < 40; i++) {
            win.messageListModel.append({
                message_id: "m" + i, body: "A message that is long enough to need more lines in a narrow window",
                from_me: false, sender_name: "Ann", sender_colour: "", avatar_url: "", shows_status: false, shows_sender: false, group_place: "alone",
                is_media: false, is_info: false, is_local: false, is_start_of_day: false, media_url: "", media_state: "ready",
                thumbnail_url: "", mime_type: "", media_width: 0, media_height: 0, transport_type: 4, section_date: "Today",
                time: "12:04", status: "read", reply_to: "", reply_name: "", reply_text: "", link_url: "", link_host: "",
                link_title: "", link_text: "", link_image: "", reactions: ""
            })
        }
        const list = find(win.pageStack, item => item.scrollToLatestMessage !== undefined)
        list.scrollToLatestMessage()
        for (const width of [480, 1100, 480]) {
            win.width = width
            wait(200)
            tryVerify(() => list.atYEnd && win.userAtBottom)
        }
        mouseWheel(list, 100, 100, 0, 240)
        tryVerify(() => !win.userAtBottom)
    }
}
