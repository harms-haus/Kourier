import QtQuick

// Stands in for the Rust model.
ListModel {
    property bool loading: false
    property bool loading_more: false
    property int markedRead: 0
    property int typed: 0
    property var sent: []

    signal thumbnail_ready(string file_url, string thumbnail_url)
    signal media_ready(string url, string mime_type)
    signal message_arrived()
    signal failed(string text)

    function watch() {}
    function load(id) {}
    function load_more() {}
    function mark_latest_as_read() { markedRead += 1 }
    function send_message(text) { sent.push(text) }
    property bool acceptFiles: true
    function send_media(url, caption) {
        if (acceptFiles) {
            sent.push(url + "|" + caption)
        }
        return acceptFiles
    }
    function send_typing() { typed += 1 }
}
