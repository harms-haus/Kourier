import QtQuick
import "colors.js" as Colors

// The names of all colors in the window. Surfaces come first, each with what is drawn on it.
QtObject {
    // Behind the panels
    required property color background
    // The conversation list and the chat
    required property color panel
    // Fields to type in, and buttons with a surface of their own
    required property color field
    // Something that opens above the rest: menus, dialogs, the emoji list
    required property color popup
    // Around a popup, and between its parts. Only decoration.
    readonly property color line: Colors.mix(popup, text, 0.16)

    // On all of the above
    required property color text
    required property color subtleText
    required property color accent
    required property color link
    required property color warning
    required property color error

    // The main action
    required property color accentInk

    required property color selected
    required property color selectedInk

    // Bubbles
    required property color received
    required property color sent
    required property color sentInk
    required property color sentSms
    required property color sentSmsInk
    required property color failed
    required property color failedInk

    // Tooltips and notices
    required property color tip
    required property color tipInk

    // On top of a picture
    readonly property color scrim: Qt.rgba(0, 0, 0, 0.6)
    readonly property color scrimInk: "white"
    // Around a picture that has the window to itself. Also takes `scrimInk`.
    readonly property color backdrop: Qt.rgba(0, 0, 0, 0.92)
    // Over the window while a dialog or the menu is open
    readonly property color dim: Qt.rgba(0, 0, 0, 0.5)

    // The surface of a preview or a quote inside a bubble. Being closer to the panel, it only makes
    // the text of the bubble easier to read.
    function inset(surface) { return Colors.mix(surface, panel, 0.4) }

    // Goes over a surface under the pointer. Black and white text stay readable.
    function hover(ink) { return Qt.alpha(ink, 0.08) }
    function pressed(ink) { return Qt.alpha(ink, 0.16) }
}
