import QtQuick
import org.kde.kirigami as Kirigami
import "emoji.js" as Emoji

// The rows of the emoji picker. Only those in view exist.
ListView {
    id: grid

    required property Theme theme
    // See EmojiPicker
    property var rows: []
    property int perRow: 8
    property int tone: 0
    // Emoji to highlight
    property var marked: []

    // For the scroll bar
    readonly property real barSpace: Kirigami.Units.largeSpacing

    // Where the keyboard is. -1 for nowhere.
    property int currentRow: -1
    property int currentColumn: 0

    // The group at the top of the view
    property int group: 0
    // The emoji under the pointer or the keyboard
    property string name

    signal chosen(var entry)
    // The user moved up from the first row.
    signal leftAtTop()
    signal typed(string text)

    function findGroup() {
        // After a jump, the rows here do not exist yet.
        forceLayout()
        const at = indexAt(1, contentY + 1)
        if (at >= 0 && at < rows.length) {
            group = rows[at].group
        }
    }

    function showGroup(index) {
        positionViewAtIndex(rows.findIndex(r => r.group === index), ListView.Beginning)
    }

    function enter() {
        forceActiveFocus()
        currentRow = -1
        moveRow(1)
    }

    function chooseFirst() {
        const first = rows.find(r => r.emoji !== undefined)
        if (first) {
            chosen(first.emoji[0])
        }
    }

    function moveRow(step) {
        let row = currentRow + step
        while (row >= 0 && row < rows.length && rows[row].emoji === undefined) {
            row += step
        }
        if (row < 0) {
            positionViewAtBeginning()
            currentRow = -1
            leftAtTop()
        } else if (row < rows.length) {
            select(row, Math.min(currentColumn, rows[row].emoji.length - 1))
        }
    }

    function moveColumn(step) {
        const column = currentColumn + step
        if (currentRow >= 0 && column >= 0 && column < rows[currentRow].emoji.length) {
            select(currentRow, column)
        }
    }

    function select(row, column) {
        currentRow = row
        currentColumn = column
        name = rows[row].emoji[column].name
        positionViewAtIndex(row, ListView.Contain)
    }

    onContentYChanged: Qt.callLater(findGroup)
    onRowsChanged: Qt.callLater(findGroup)

    clip: true
    reuseItems: true
    boundsBehavior: Flickable.StopAtBounds
    model: rows.length
    activeFocusOnTab: true
    onActiveFocusChanged: {
        if (activeFocus && currentRow < 0) {
            moveRow(1)
        }
    }

    Keys.onPressed: event => {
        event.accepted = true
        switch (event.key) {
        case Qt.Key_Up: moveRow(-1); break
        case Qt.Key_Down: moveRow(1); break
        case Qt.Key_Left: moveColumn(-1); break
        case Qt.Key_Right: moveColumn(1); break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (currentRow >= 0) {
                chosen(rows[currentRow].emoji[currentColumn])
            }
            break
        default:
            event.accepted = event.text.length > 0 && event.text >= " "
                && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
            if (event.accepted) {
                typed(event.text)
            }
        }
    }

    delegate: Item {
        id: row
        required property int index
        readonly property var content: grid.rows[index] || {}
        readonly property real cell: Math.floor((grid.width - grid.barSpace) / grid.perRow)

        width: grid.width
        height: content.title !== undefined ? Kirigami.Units.gridUnit * 1.8 : cell

        Text {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing
            verticalAlignment: Text.AlignVCenter
            text: row.content.title || ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font: grid.theme.captionFont
            color: grid.theme.colors.subtleText
            visible: text.length > 0
        }

        Row {
            Repeater {
                model: row.content.emoji || []

                EmojiCell {
                    required property int index
                    required property var modelData

                    theme: grid.theme
                    width: row.cell
                    height: row.cell
                    emoji: Emoji.withTone(modelData, grid.tone)
                    name: modelData.name
                    chosen: grid.marked.indexOf(emoji) >= 0
                    current: grid.activeFocus && grid.currentRow === row.index && grid.currentColumn === index
                    onHoveredChanged: {
                        if (hovered) {
                            grid.name = name
                        }
                    }
                    onClicked: grid.chosen(modelData)
                }
            }
        }
    }
}
