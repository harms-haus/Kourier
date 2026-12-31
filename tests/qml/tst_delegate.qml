import QtQuick
import QtTest
import org.kourier
import "../../src/qml"

// A hostile message must not become markup that makes Qt fetch something.
Item {
    id: root
    width: 600
    height: 400

    property int statusVisibleIndex: -1
    MessageList { id: model }
    property alias messageListModel: model
    property var mediaViewerDialog: ({})
    property var reactionBar: ({ visible: false })
    function react(id, emoji) { model.react(id, emoji) }
    readonly property string attack: '<img src="http://127.0.0.1:9/x">'

    Component {
        id: delegate
        MessageDelegate {
            index: 0; from_me: false; time: ""; status: "received"; section_date: "Today"
            media_url: ""; media_state: "loading"; is_media: false; avatar_url: ""
            transport_type: 4; mime_type: ""; message_id: "1"; thumbnail_url: ""
            media_width: 0; media_height: 0; is_start_of_day: true; is_local: false
            body: root.attack
            sender_name: root.attack; sender_colour: ""; shows_sender: true
            reactions: JSON.stringify([{ emoji: root.attack, names: [root.attack], mine: false }])
            reply_to: "0"; reply_name: root.attack; reply_text: root.attack
            link_url: "https://a.example"; link_host: root.attack; link_title: root.attack
            link_text: root.attack; link_image: ""; is_info: false
            width: 600
        }
    }

    TestCase {
        name: "Delegate"
        when: windowShown

        function texts(item) {
            let found = item.text === undefined || item.textFormat === undefined ? [] : [item]
            for (const child of item.children) {
                found = found.concat(texts(child))
            }
            return found
        }

        function test_hostile_body_data() {
            return [{ tag: "bubble", notice: false }, { tag: "notice", notice: true }]
        }

        function test_hostile_body(data) {
            const item = createTemporaryObject(delegate, root, { is_info: data.notice })
            verify(item)
            const showing = texts(item).filter(t => t.text.includes("127.0.0.1"))
            // The body in the bubble and in the notice, the sender, the quote (2), the link
            // card (3) and a reaction. A hidden part must be safe too.
            verify(showing.length >= 9, showing.length)
            compare(showing.filter(t => t.textFormat === Text.RichText).length, 1)
            for (const t of showing) {
                verify(t.textFormat === Text.PlainText || !/<img/i.test(t.text), t.text)
                verify(t.textFormat !== Text.AutoText)
            }
        }

        function test_a_preview_is_asked_for_again_when_the_text_changes() {
            const item = createTemporaryObject(delegate, root)
            verify(model.requested.includes("1"))
            model.requested = []
            item.body = "other"
            compare(model.requested, ["1"])
        }

        function pill(item, emoji) {
            const label = texts(item).find(t => t.text === emoji)
            return label.parent
        }

        function test_a_tap_on_a_reaction_does_only_that() {
            const item = createTemporaryObject(delegate, root, {
                reactions: JSON.stringify([
                    { emoji: "A", names: ["Ann"], mine: false, is_picture: false },
                    { emoji: "B", names: ["Bob"], mine: false, is_picture: true }
                ])
            })
            root.statusVisibleIndex = -1
            waitForRendering(item)
            mouseClick(pill(item, "A"))
            compare(model.reacted, ["A"])
            compare(root.statusVisibleIndex, -1)
            mouseClick(pill(item, "B"))
            compare(model.reacted, ["A"], "a picture cannot be sent")
        }

        function test_a_tap_on_a_quote_does_only_that() {
            const item = createTemporaryObject(delegate, root, { reply_name: "Quoted", index: 5 })
            root.statusVisibleIndex = -1
            waitForRendering(item)
            let went = ""
            item.quoteClicked.connect(id => went = id)
            mouseClick(texts(item).find(t => t.text === "Quoted"))
            compare(went, "0")
            compare(root.statusVisibleIndex, -1)
        }

        function test_only_rcs_messages_can_be_answered() {
            const item = createTemporaryObject(delegate, root)
            verify(item.canAnswer)
            item.transport_type = 1
            verify(!item.canAnswer)
            item.transport_type = 4
            item.is_local = true
            verify(!item.canAnswer)
        }
    }
}
