import QtQuick
import QtQuick.Templates as T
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

    // `item` is what the user clicked, and `spot` the part of it to open beside. The bar never covers
    // the spot, because the second click of a double click would choose an emoji.
    function showFor(messageId, bubble, alignRight, item, spot) {
        close()
        this.messageId = messageId
        this.alignRight = alignRight
        list = fullPicker.store.split(fullPicker.store.bar)
        anchor = bubble
        place(item.mapToItem(parent, spot))
        open()
    }

    // Beside the spot, away from the message. Above or below it where the window is too narrow.
    function place(spot) {
        const within = (at, size, room) => Math.max(margins, Math.min(at, room - margins - size))
        const above = spot.top - margins
        const below = parent.height - margins - spot.bottom
        const half = parent.height / 2
        maxHeight = half - topPadding - bottomPadding
        const beside = alignRight ? spot.left - width : spot.right
        if (beside === within(beside, width, parent.width)) {
            x = beside
            y = within(spot.top + (spot.height - height) / 2, height, parent.height)
            return
        }
        maxHeight = Math.min(half, Math.max(above, below)) - topPadding - bottomPadding
        x = within(alignRight ? spot.right - width : spot.left, width, parent.width)
        y = above > below ? spot.top - height : spot.bottom
    }

    padding: Kirigami.Units.smallSpacing
    background: Rectangle {
        radius: Math.min(height / 2, picker.theme.panelRadius)
        color: picker.theme.colors.popup
        border.width: 1
        border.color: picker.theme.colors.line
    }
    implicitWidth: contentWidth + leftPadding + rightPadding
    implicitHeight: contentHeight + topPadding + bottomPadding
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

            T.ScrollBar.vertical: ThinScrollBar {
                theme: picker.theme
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
                theme: picker.theme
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
            theme: picker.theme
            name: "More emoji"
            current: bar.activeFocus && bar.current === bar.count
            onClicked: bar.choose(bar.count)

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "list-add"
                color: picker.theme.colors.text
                isMask: true
            }
            Tip {
                theme: picker.theme
                text: "More emoji"
                shown: parent.hovered
            }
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
            fullPicker.choose(anchor, emoji => picked(id, emoji), {
                canEditBar: true, alignRight: alignRight, over: Qt.rect(x, y, width, height)
            })
        }
    }
}
