import QtQuick

// Marks misspelled words in a TextEdit with KDE's spell checker, as the KDE style does. Without it,
// the text just goes unchecked.
Loader {
    id: speller

    required property Item field
    required property color markColor
    readonly property bool available: status === Loader.Ready
    readonly property var checker: item ? item.checker : null
    // Starts with what the user chose in the KDE settings.
    property bool on: item !== null && item.wanted

    asynchronous: true
    // By name, because the checker comes from a module that may be missing.
    Component.onCompleted: setSource("SpellChecker.qml", { spelling: speller })
}
