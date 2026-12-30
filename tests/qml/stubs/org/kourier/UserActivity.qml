import QtQuick

// Stands in for the C++ type.
QtObject {
    property bool away: false
    property int watched: 0

    function watch(idleMs) { watched = idleMs }
}
