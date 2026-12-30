import QtQuick

// Stands in for the Rust model.
QtObject {
    property bool logged_in: false
    property bool login_in_progress: false
    property string pairing_emoji
    property string status_message
    property string connection_status

    signal initialized(bool logged_in)
    signal notice(string text)

    function initialize() {}
    function start_login(remember) {}
    function cancel_login() {}
    function logout() {}
    function activate() {}
    function clear_cache() {}
}
