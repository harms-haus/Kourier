import QtQuick
import QtTest
import org.kourier
import "../../src/qml"

// A hostile message must not become markup that makes Qt fetch something.
Item {
    id: root
    width: 600
    height: 400

    MessageList { id: model }
    property alias messageListModel: model
    property var mediaViewer: ({})
    readonly property Theme theme: Theme {}
    property var reactionBar: ({ visible: false })
    property var messageMenu: ({})
    function react(id, emoji) { model.react(id, emoji) }
    readonly property string attack: '<img src="http://127.0.0.1:9/x">'

    Component {
        id: delegate
        MessageDelegate {
            app: root
            group_place: "alone"
            index: 0; from_me: false; time: ""; status: "received"; section_date: "Today"
            media_url: ""; media_state: "loading"; is_media: false; avatar_url: ""
            transport_type: 4; mime_type: ""; message_id: "1"; thumbnail_url: ""
            media_width: 0; media_height: 0; is_start_of_day: true; is_local: false
            body: root.attack
            sender_name: root.attack; sender_colour: ""; shows_sender: true
            reactions: JSON.stringify([{ emoji: root.attack, names: [root.attack], mine: false }])
            reply_to: "0"; reply_name: root.attack; reply_text: root.attack
            link_url: "https://a.example"; link_host: root.attack; link_title: root.attack
            link_text: root.attack; link_image: ""; is_info: false; shows_status: false
            width: 600
        }
    }

    Component {
        id: photo
        BubbleMedia {
            theme: root.theme
            maxWidth: 300
            maxHeight: 300
            isVideo: false
            url: Qt.resolvedUrl("files/wide.png")
        }
    }

    Component {
        id: tip
        Tip {
            theme: root.theme
            text: root.attack
            shown: false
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
            // The body, the sender, the quote (2), the link card (3) and a reaction, which a notice has not
            verify(showing.length >= (data.notice ? 7 : 8), showing.length)
            compare(showing.filter(t => t.textFormat === Text.RichText).length, data.notice ? 0 : 1)
            compare(showing.filter(t => t.text === root.attack && t.textFormat === Text.PlainText).length, 7)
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
            waitForRendering(item)
            mouseClick(pill(item, "A"))
            compare(model.reacted, ["A"])
            mouseClick(pill(item, "B"))
            compare(model.reacted, ["A"], "a picture cannot be sent")
        }

        function test_a_tap_on_a_quote_does_only_that() {
            const item = createTemporaryObject(delegate, root, { reply_name: "Quoted", index: 5 })
            waitForRendering(item)
            let went = ""
            item.quoteClicked.connect(id => went = id)
            mouseClick(texts(item).find(t => t.text === "Quoted"))
            compare(went, "0")
        }

        function test_a_tooltip_is_plain_text_and_exists_only_while_it_shows() {
            const item = createTemporaryObject(tip, root)
            compare(item.item, null)
            item.shown = true
            tryVerify(() => item.item.opened)
            compare(item.item.contentItem.text, root.attack)
            compare(item.item.contentItem.textFormat, Text.PlainText)
            item.shown = false
            compare(item.item, null)
        }

        function test_a_failed_message_says_so_data() {
            return [{ tag: "failed", status: "failed", says: true }, { tag: "read", status: "read", says: false }]
        }

        function test_a_failed_message_says_so(data) {
            const item = createTemporaryObject(delegate, root, { from_me: true, status: data.status, index: 5 })
            compare(texts(item).some(t => t.visible && t.text.startsWith("Failed to send")), data.says)
        }

        function test_a_message_has_a_name_for_a_screen_reader_data() {
            return [
                { tag: "text", is: { sender_name: "Ann" }, name: "Ann, Hello, 12:04" },
                { tag: "mine", is: { from_me: true }, name: "You, Hello, 12:04" },
                { tag: "refused", is: { is_media: true, media_state: "refused", sender_name: "Ann", time: "12:04" }, name: "Ann, Picture that cannot be shown, Hello, 12:04" },
                { tag: "failed", is: { from_me: true, status: "failed" }, name: "You, Hello, 12:04, Failed to send" },
                { tag: "delivered", is: { from_me: true, shows_status: true }, name: "You, Hello, 12:04, Delivered" },
                { tag: "picture", is: { sender_name: "Ann", is_media: true, body: "" }, name: "Ann, Picture, 12:04" },
                { tag: "video", is: { sender_name: "Ann", is_media: true, mime_type: "video/mp4" }, name: "Ann, Video, Hello, 12:04" },
                { tag: "info", is: { is_info: true }, name: "Hello" }
            ]
        }

        function test_a_message_has_a_name_for_a_screen_reader(data) {
            const item = createTemporaryObject(delegate, root, Object.assign({ body: "Hello", time: "12:04" }, data.is))
            compare(item.Accessible.name, data.name)
            compare(item.Accessible.role, Accessible.ListItem)
        }

        // The file is 200 by 100 pixels.
        function test_a_photo_is_whole_when_the_server_has_the_wrong_shape_data() {
            return [
                { tag: "right", width: 2000, height: 1000, cut: true },
                { tag: "nearly", width: 2000, height: 1040, cut: true },
                { tag: "turned", width: 1000, height: 2000, cut: false },
                { tag: "a band", width: 2000, height: 200, cut: false }
            ]
        }

        function test_a_photo_is_whole_when_the_server_has_the_wrong_shape(data) {
            const item = createTemporaryObject(photo, root, { pixelWidth: data.width, pixelHeight: data.height })
            const size = [item.implicitWidth, item.implicitHeight]
            const image = item.children.find(child => child.decodedWidth !== undefined)
            tryCompare(image, "status", Image.Ready)
            compare([item.implicitWidth, item.implicitHeight], size, "nothing jumps")
            compare(image.crop, data.cut)
            const drawn = image.children[0]
            compare(Math.round(drawn.width / drawn.height * 100), 200)
            if (!data.cut) {
                verify(drawn.width <= item.width + 0.01 && drawn.height <= item.height + 0.01)
            }
        }

        function test_a_refused_picture_says_so_data() {
            return [
                { tag: "another try", state: "failed", width: 0, retry: true, note: false },
                { tag: "refused", state: "refused", width: 0, retry: false, note: true },
                { tag: "refused and small", state: "refused", width: 60, retry: false, note: false },
            ]
        }
        // Another try can only fail again, so there is no button for it.
        function test_a_refused_picture_says_so(data) {
            const item = createTemporaryObject(photo, root, { url: "", mediaState: data.state, pixelWidth: data.width, pixelHeight: data.width })
            verify(waitForRendering(item))
            const shows = words => texts(item).some(text => text.visible && text.text === words)
            compare(shows("Load picture"), data.retry)
            compare(shows("This picture cannot be shown"), data.note)
            const icon = findChild(item, "refusedIcon")
            compare(icon !== null, data.state === "refused")
            if (icon) {
                const at = icon.mapToItem(item, 0, 0)
                verify(at.x >= 0 && at.y >= 0 && at.x + icon.width <= item.width && at.y + icon.height <= item.height)
            }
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
