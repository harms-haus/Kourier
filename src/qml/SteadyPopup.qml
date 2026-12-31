import QtQuick
import QtQuick.Controls as Controls

// A popup for a button that may get a double click. The second click does nothing. Later ones
// outside only close it.
Controls.Popup {
    // Shortly after opening
    readonly property alias settling: timer.running
    // Closes when this is gone, for example with its message.
    property Item anchor

    modal: true
    dim: false
    focus: true
    closePolicy: settling ? Controls.Popup.CloseOnEscape
        : Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside

    onAnchorChanged: if (anchor === null) {
        close()
    }
    onAboutToShow: timer.restart()

    Timer {
        id: timer
        interval: Application.styleHints.mouseDoubleClickInterval + 100
    }
}
