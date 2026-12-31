import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// The emoji picker, near the item it is for. The window has one for everything.
SteadyPopup {
    id: popup

    required property EmojiStore store
    property var _picked: null
    property bool _staysOpen: false

    // Calls `picked(emoji)`, which notes the emoji as used. With `staysOpen`, for each emoji until the user closes it.
    function choose(anchor, picked, options) {
        _picked = picked
        popup.anchor = anchor
        _staysOpen = options.staysOpen === true
        picker.canEditBar = options.canEditBar === true
        const at = anchor.mapToItem(parent, 0, 0)
        const above = at.y - height
        x = at.x + (options.alignRight === true ? anchor.width - width : 0)
        y = above >= 0 ? above : at.y + anchor.height
        open()
    }

    parent: Controls.Overlay.overlay
    width: Math.min(Kirigami.Units.gridUnit * 19, parent ? parent.width - margins * 2 : 0)
    height: Math.min(Kirigami.Units.gridUnit * 26, parent ? parent.height - margins * 2 : 0)
    margins: Kirigami.Units.smallSpacing
    padding: Kirigami.Units.largeSpacing

    onAboutToShow: picker.reset()
    onAboutToHide: _picked = null

    contentItem: Item {
        EmojiPicker {
            id: picker
            anchors.fill: parent
            store: popup.store
            onPicked: emoji => {
                const picked = popup._picked
                if (picked === null) {
                    return // Closing already
                }
                if (!popup._staysOpen) {
                    popup.close()
                }
                picked(emoji)
            }
        }
        // The picker can cover the button that opened it. The second click of a double click
        // must not choose the emoji that is there now.
        MouseArea {
            anchors.fill: parent
            visible: popup.settling
        }
    }
}
