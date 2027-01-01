import QtQuick

// Stands in for the Rust model.
ListModel {
    property bool loading: false
    property bool loading_more: false
    property int markedRead: 0
    property int typed: 0
    property var sent: []
    property var replies: []
    property bool link_previews: true
    property var requested: []

    signal thumbnail_ready(string file_url, string thumbnail_url)
    signal media_ready(string url, string mime_type)
    signal message_arrived()
    signal failed(string text)

    function watch() {}
    function load(id) {}
    function load_more() {}
    function mark_latest_as_read() { markedRead += 1 }
    property int cancelledMarking: 0
    function cancel_marking_read() { cancelledMarking += 1 }
    function send_message(text, replyTo) {
        sent.push(text)
        replies.push(replyTo)
    }
    property var reacted: []
    property bool addsReaction: true
    function react(id, emoji) {
        reacted.push(emoji)
        return addsReaction
    }
    function open_media(id) {}
    function stop_link_previews() {}
    function row_of(id) {
        for (let i = 0; i < count; i++) {
            if (get(i).message_id === id) {
                return i
            }
        }
        return -1
    }
    function request_link_preview(id) { requested.push(id) }
    property bool acceptFiles: true
    function send_media(url, caption, replyTo) {
        if (acceptFiles) {
            sent.push(url + "|" + caption)
            replies.push(replyTo)
        }
        return acceptFiles
    }
    function get_file_size(url) { return 1000 }
    // Pictures that would take too long
    property var slow: []
    function request_thumbnail(url) {
        if (!slow.includes(url)) {
            thumbnail_ready(url, url)
        }
    }
    function send_typing() { typed += 1 }
}
