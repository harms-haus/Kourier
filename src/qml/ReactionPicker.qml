import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import "emoji.js" as Emoji

// The bar of emoji to react with. The window has one, which goes to the message it is for.
SteadyPopup {
    id: picker

    // What "+" opens. The user decides there what is on the bar.
    required property EmojiPopup fullPicker

    property string messageId
    property bool alignRight: false
    // Room for the rows
    property real maxHeight: 0
    property var list: []
    readonly property int perRow: 8
    property bool _wantsMore: false

    signal picked(string messageId, string emoji)

    // `button` is what the user clicked. The bar never covers it, because the second click of a
    // double click would choose an emoji.
    function showFor(messageId, bubble, alignRight, button) {
        close()
        this.messageId = messageId
        this.alignRight = alignRight
        list = fullPicker.store.split(fullPicker.store.bar)
        anchor = bubble
        place(button)
        open()
    }

    // Above the message, below it, or else on the side of the button with more room.
    function place(button) {
        const area = parent
        const message = anchor.mapToItem(area, 0, 0, anchor.width, anchor.height)
        const clicked = button.mapToItem(area, 0, 0, button.width, button.height)
        const bottom = area.height - margins
        const above = clicked.top - margins
        const below = bottom - clicked.bottom
        maxHeight = Math.min(area.height / 2, Math.max(above, below)) - topPadding - bottomPadding
        const free = top => top >= margins && top + height <= bottom
            && (top + height <= clicked.top || top >= clicked.bottom)
        const best = [message.top - height, message.bottom].find(free)
        y = best !== undefined ? best : above > below ? clicked.top - height : clicked.bottom
        x = alignRight ? message.right - width : message.left
    }

    parent: Controls.Overlay.overlay
    padding: Kirigami.Units.smallSpacing
    margins: Kirigami.Units.smallSpacing
    // A closing popup gives the focus back at its very end. The full picker opens after that.
    exit: null

    contentItem: Item {
        id: bar

        readonly property real cell: Math.round(Kirigami.Units.gridUnit * 1.7)
        readonly property int count: picker.list.length
        readonly property int rows: Math.max(1, Math.ceil(count / picker.perRow))
        readonly property int fittingRows: Math.max(1, Math.min(5, Math.floor(picker.maxHeight / cell)))
        readonly property int shownRows: Math.min(rows, fittingRows)
        readonly property bool scrolls: rows > shownRows
        // "+" follows the last emoji, also behind a full row. It stays in view when the rest scrolls.
        readonly property int plusColumn: scrolls ? picker.perRow : count - (rows - 1) * picker.perRow
        property int current: 0

        implicitWidth: Math.max(plusColumn + 1, Math.min(count, picker.perRow)) * cell
        implicitHeight: shownRows * cell
        focus: true

        function choose(index) {
            picker._wantsMore = index >= count
            picker.close()
            if (index < count) {
                picker.picked(picker.messageId, picker.list[index])
            }
        }

        function moveTo(index) {
            current = Math.max(0, Math.min(count, index))
            if (current < count) {
                grid.positionViewAtIndex(current, GridView.Contain)
            }
        }

        Keys.onLeftPressed: moveTo(current - 1)
        Keys.onRightPressed: moveTo(current + 1)
        Keys.onUpPressed: moveTo(current - picker.perRow)
        Keys.onDownPressed: moveTo(current + picker.perRow)
        Keys.onReturnPressed: choose(current)
        Keys.onEnterPressed: choose(current)
        Keys.onSpacePressed: choose(current)

        GridView {
            id: grid
            width: picker.perRow * bar.cell
            height: parent.height
            cellWidth: bar.cell
            cellHeight: bar.cell
            interactive: bar.scrolls
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            model: picker.list

            Controls.ScrollBar.vertical: Controls.ScrollBar {
                parent: bar
                x: grid.width
                height: bar.height - bar.cell
                visible: bar.scrolls
            }

            delegate: EmojiCell {
                required property int index
                required property string modelData

                width: bar.cell
                height: bar.cell
                emoji: modelData
                name: "React with " + Emoji.nameOf(modelData)
                current: bar.activeFocus && bar.current === index
                onClicked: bar.choose(index)
            }
        }

        EmojiCell {
            x: bar.plusColumn * bar.cell
            y: (bar.shownRows - 1) * bar.cell
            width: bar.cell
            height: bar.cell
            name: "More emoji"
            current: bar.activeFocus && bar.current === bar.count
            onClicked: bar.choose(bar.count)

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "list-add"
            }
            Controls.ToolTip.text: "More emoji"
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    onOpened: {
        bar.moveTo(0)
        bar.forceActiveFocus()
    }
    onClosed: {
        if (_wantsMore && anchor) {
            _wantsMore = false
            const id = messageId
            fullPicker.choose(anchor, emoji => picked(id, emoji), { canEditBar: true, alignRight: alignRight })
        }
    }
}
