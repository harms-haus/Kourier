import QtQuick

// Keeps the notifications instead of showing them.
QtObject {
    enum ActivationReason { Unknown, Context, DoubleClick, Trigger, MiddleClick }
    enum MessageIcon { NoIcon, Information, Warning, Critical }

    component Icon: QtObject {
        property url source
    }

    property bool visible
    property string tooltip
    property var menu
    property Icon icon: Icon {}
    property var shown: []

    signal activated(int reason)

    function showMessage(title, text, icon, msecs) { shown.push(title) }
}
