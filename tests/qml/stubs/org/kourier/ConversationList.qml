import QtQuick

// Stands in for the Rust model.
ListModel {
    property bool loading: false
    property var read: []

    signal new_text(string conversation_id, string name, string preview)
    signal failed(string text)

    function watch() {}
    function load_more() {}
    function row_of(id) {
        for (let row = 0; row < count; row++) {
            if (get(row).conversation_id === id) {
                return row
            }
        }
        return -1
    }
    function picture_of(id) {
        const row = row_of(id)
        return row < 0 ? "" : get(row).avatar_url
    }
    function apply_filter(filter) {}
    function mark_conversation_read(id) { read.push(id) }
    function update_preview(id, preview) {}
}
