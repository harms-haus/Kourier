import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import "emoji.js" as Emoji

// Changes the order of the reaction bar and takes emoji off it.
ColumnLayout {
    id: editor

    required property EmojiStore store
    required property Theme theme

    // Room for the emoji. More of them scroll.
    required property real maxHeight
    readonly property int perRow: 8

    function shown() {
        const list = []
        for (let i = 0; i < order.count; i++) {
            list.push(order.get(i).emoji)
        }
        return list
    }

    function read() {
        if (shown().join(" ") === store.split(store.bar).join(" ")) {
            return // Our own change. Building the items again would lose the focus.
        }
        order.clear()
        for (const emoji of store.split(store.bar)) {
            order.append({ emoji: emoji })
        }
    }

    // Keeps an emoji in view that moves or has the focus.
    function reveal(index) {
        const top = Math.floor(index / perRow) * grid.rowHeight
        view.contentY = Math.max(top + grid.rowHeight - view.height, Math.min(view.contentY, top))
    }

    function save() {
        store.setBar(shown())
    }

    function move(from, to) {
        if (to >= 0 && to < order.count && to !== from) {
            order.move(from, to, 1)
            reveal(to)
        }
    }

    function remove(index) {
        order.remove(index)
        save()
    }

    spacing: Kirigami.Units.smallSpacing
    Component.onCompleted: read()
    onVisibleChanged: if (visible) {
        read()
    }

    Connections {
        target: editor.store
        function onBarChanged() { editor.read() }
    }

    ListModel { id: order }

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            text: "Click emoji in the list to add or remove them. Drag these to change the order."
            textFormat: Text.PlainText
            font: editor.theme.captionFont
            color: editor.theme.colors.subtleText
            wrapMode: Text.Wrap
        }
        PillButton {
            theme: editor.theme
            display: T.AbstractButton.TextBesideIcon
            text: "Reset"
            icon.name: "edit-undo"
            ink: editor.theme.colors.text
            enabled: editor.store.bar !== editor.store.defaultBar
            onClicked: editor.store.bar = editor.store.defaultBar
        }
    }

    Item {
        Layout.fillWidth: true
        // At least one row
        Layout.preferredHeight: Math.min(view.contentHeight, Math.max(editor.maxHeight, grid.rowHeight))

        Kirigami.WheelHandler {
            target: view
        }

        Flickable {
            id: view
            anchors.fill: parent
            T.ScrollBar.vertical: ThinScrollBar {
                theme: editor.theme
            }
            contentHeight: Math.ceil(order.count / editor.perRow) * grid.rowHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Grid {
                id: grid

                readonly property real cell: Math.floor((view.width - Kirigami.Units.largeSpacing) / editor.perRow)
                readonly property real rowHeight: Math.round(Kirigami.Units.gridUnit * 2.2)
                // The cell size that the emoji have their places for
                property real placedCell: 0

                columns: editor.perRow
                onPositioningComplete: placedCell = cell
                // Shows how the order changes. A new size moves the emoji at once.
                move: Transition {
                    enabled: grid.cell === grid.placedCell
                    NumberAnimation { properties: "x,y"; duration: Kirigami.Units.shortDuration }
                }

                Repeater {
                    id: chips
                    model: order

                    Rectangle {
                        id: chip
                        required property int index
                        required property string emoji

                        width: grid.cell
                        height: grid.rowHeight
                        radius: editor.theme.tipRadius
                        color: drag.pressed ? editor.theme.colors.selected : "transparent"
                        border.width: activeFocus ? 2 : 1
                        onActiveFocusChanged: if (activeFocus) {
                            editor.reveal(index)
                        }
                        border.color: activeFocus ? editor.theme.colors.accent : editor.theme.colors.line
                        activeFocusOnTab: true

                        Accessible.role: Accessible.Button
                        Accessible.name: Emoji.nameOf(emoji) + ". Control and arrow keys move it, Delete removes it."

                        Keys.onPressed: event => {
                            const step = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0
                            if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                                event.accepted = true
                                editor.remove(chip.index)
                            } else if (step !== 0) {
                                event.accepted = true
                                const to = chip.index + step
                                if (event.modifiers & Qt.ControlModifier) {
                                    editor.move(chip.index, to)
                                    editor.save()
                                }
                                const next = chips.itemAt(to)
                                if (next) {
                                    next.forceActiveFocus()
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: chip.emoji
                            color: editor.theme.colors.text
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(Kirigami.Units.gridUnit * 1.25)
                        }

                        MouseArea {
                            id: drag
                            anchors.fill: parent
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            preventStealing: true
                            onPressed: chip.forceActiveFocus()
                            onPositionChanged: mouse => {
                                const at = mapToItem(grid, mouse.x, mouse.y)
                                const column = Math.max(0, Math.min(editor.perRow - 1, Math.floor(at.x / grid.cell)))
                                const row = Math.max(0, Math.floor(at.y / grid.rowHeight))
                                editor.move(chip.index, Math.min(row * editor.perRow + column, order.count - 1))
                            }
                            onReleased: editor.save()
                            onCanceled: editor.read()
                        }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 1
                            width: Math.round(Kirigami.Units.gridUnit * 0.8)
                            height: width
                            radius: width / 2
                            color: editor.theme.colors.subtleText

                            Kirigami.Icon {
                                anchors.fill: parent
                                anchors.margins: 2
                                source: "window-close-symbolic"
                                color: editor.theme.colors.popup
                                isMask: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: editor.remove(chip.index)
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: order.count === 0
        text: "The bar is empty. It still shows \"+\"."
        textFormat: Text.PlainText
        font: editor.theme.captionFont
        color: editor.theme.colors.subtleText
    }
}
