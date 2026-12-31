import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// A popup for a button that may get a double click. The second click does nothing. Later ones
// outside only close it.
T.Popup {
    id: popup

    required property Theme theme
    // Shortly after opening
    readonly property alias settling: timer.running
    // Closes when this is gone, for example with its message.
    property Item anchor

    parent: T.Overlay.overlay
    margins: Kirigami.Units.smallSpacing
    background: Rectangle {
        radius: popup.theme.popupRadius
        color: popup.theme.colors.popup
        border.width: 1
        border.color: popup.theme.colors.line
    }
    modal: true
    dim: false
    focus: true
    closePolicy: settling ? T.Popup.CloseOnEscape
        : T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside

    onAnchorChanged: if (anchor === null) {
        close()
    }
    onAboutToShow: timer.restart()

    Timer {
        id: timer
        // Longer, because a timer can be early.
        interval: Application.styleHints.mouseDoubleClickInterval + 100
    }
}
