import QtQuick

// Stands in for the Rust model.
ListModel {
    property bool loading: false
    property var read: []

    signal new_text(string conversation_id, string name, string preview)
    signal failed(string text)

    function watch() {}
    function load_more() {}
    function apply_filter(filter) {}
    function mark_conversation_read(id) { read.push(id) }
    function update_preview(id, preview) {}
}
