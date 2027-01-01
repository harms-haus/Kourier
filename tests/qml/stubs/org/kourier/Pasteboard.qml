import QtQuick

// Stands in for the Rust object. `holds` is "text", "picture" or a list of files. The tests end the
// work on a picture with `finish`.
QtObject {
    property bool busy: false
    property var holds: "text"
    property int pastes: 0
    property var discarded: []

    signal added(string url)
    signal failed(string text)

    function can_paste() { return holds !== "text" }
    property var repeats: []
    function paste(repeated) {
        pastes += 1
        repeats.push(repeated)
        if (holds === "picture") {
            busy = true
        } else if (holds !== "text") {
            holds.forEach(url => added(url))
        }
        return holds !== "text"
    }
    function finish(url) {
        if (busy) {
            busy = false
            added(url)
        }
    }
    function cancel() { busy = false }
    function discard(url) { discarded.push(url) }
}
