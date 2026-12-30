import QtQuick
import QtTest
import "../../src/qml"

// A hostile message must not become markup that makes Qt fetch something.
Item {
    id: root
    width: 600
    height: 400

    property int statusVisibleIndex: -1
    property var messageListModel: ({})
    property var mediaViewerDialog: ({})
    readonly property string attack: '<img src="http://127.0.0.1:9/x">'

    Component {
        id: delegate
        MessageDelegate {
            index: 0; from_me: false; time: ""; status: "received"; section_date: "Today"
            media_url: ""; media_state: "loading"; is_media: false; avatar_url: ""
            transport_type: 4; mime_type: ""; message_id: "1"; thumbnail_url: ""
            media_width: 0; media_height: 0; is_start_of_day: true; is_local: false
            body: root.attack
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
            // One in the bubble and one in the notice. Only one of them is visible.
            compare(showing.length, 2)
            compare(showing.filter(t => t.textFormat === Text.RichText).length, 1)
            for (const t of showing) {
                verify(t.textFormat === Text.PlainText || !/<img/i.test(t.text), t.text)
                verify(t.textFormat !== Text.AutoText)
            }
        }
    }
}
