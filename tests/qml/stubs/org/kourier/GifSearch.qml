import QtQuick

// Stands in for the Rust object. The tests send the signals.
QtObject {
    property string key_state: "saved"
    property bool busy: false
    property bool has_more: false
    property string problem: ""
    property var calls: []

    signal found(string titles)
    signal preview_ready(int row, string url)
    signal chosen(string url)
    signal key_changed()

    function open() { calls.push("open") }
    function close() { calls.push("close") }
    function stop() { calls.push("stop") }
    function search(text) { calls.push("search " + text) }
    function load_more() { calls.push("more") }
    function choose(row) { calls.push("choose " + row) }
    function save_key(key) { calls.push("save " + key) }
    function remove_key() { calls.push("remove") }
}
