import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import "emoji.js" as Emoji

// All emoji in one list, with a search and a tab for each group.
ColumnLayout {
    id: picker

    required property EmojiStore store
    required property Theme theme
    // Offers to change the reaction bar.
    property bool canEditBar: false
    property bool editing: false

    readonly property int perRow: 8
    readonly property InputField field: search.field
    readonly property bool searching: field.text.trim().length > 0
    // The list row by row: { group, title } or { group, emoji: [{ emoji, name, toned }] }
    property var rows: []
    property var tabs: []

    signal picked(string emoji)

    // Shows everything again, with the emoji used last on top.
    function reset() {
        editing = false
        field.clear()
        fill()
        list.positionViewAtBeginning()
        field.forceActiveFocus()
    }

    function fill() {
        const found = []
        const add = (group, title, emoji) => {
            if (title.length > 0) {
                found.push({ group: group, title: title })
            }
            for (let i = 0; i < emoji.length; i += perRow) {
                found.push({ group: group, emoji: emoji.slice(i, i + perRow) })
            }
        }
        // Not `searching`, which can still be the old value while the text changes.
        if (field.text.trim().length > 0) {
            add(0, "", Emoji.search(field.text))
            tabs = []
        } else {
            const groups = Emoji.groups()
            const recent = store.split(store.recent)
            if (recent.length > 0) {
                groups.unshift({
                    name: "Most recently used", icon: "🕒",
                    emoji: recent.map(e => ({ emoji: e, name: Emoji.nameOf(e) }))
                })
            }
            groups.forEach((g, i) => add(i, g.name, g.emoji))
            tabs = groups.map(g => ({ name: g.name, icon: g.icon }))
        }
        rows = found
        list.currentRow = -1
    }

    function choose(entry) {
        const emoji = Emoji.withTone(entry, store.tone)
        if (editing) {
            store.toggleOnBar(emoji)
        } else {
            picked(emoji)
        }
    }

    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        SearchPill {
            id: search
            Layout.fillWidth: true
            theme: picker.theme
            color: picker.theme.colors.inset(picker.theme.colors.popup)
            hint: "Search emoji…"
            onTextChanged: {
                picker.fill()
                list.positionViewAtBeginning()
            }
            Keys.onDownPressed: list.enter()
            // Without a search it could be the key press that opened the picker.
            Keys.onReturnPressed: if (picker.searching) {
                list.chooseFirst()
            }
            Keys.onEnterPressed: if (picker.searching) {
                list.chooseFirst()
            }
        }

        EmojiCell {
            theme: picker.theme
            emoji: "✋" + Emoji.tones[picker.store.tone]
            name: "Skin tone"
            current: activeFocus
            activeFocusOnTab: true
            onClicked: tones.open()
            Keys.onReturnPressed: tones.open()
            Keys.onSpacePressed: tones.open()

            Tip {
                theme: picker.theme
                text: "Skin tone"
                shown: parent.hovered && !tones.visible
            }

            T.Popup {
                id: tones
                y: parent.height
                x: parent.width - width
                implicitWidth: contentWidth + leftPadding + rightPadding
                implicitHeight: contentHeight + topPadding + bottomPadding
                margins: Kirigami.Units.smallSpacing
                padding: Kirigami.Units.smallSpacing
                focus: true
                background: Rectangle {
                    radius: picker.theme.popupRadius
                    color: picker.theme.colors.popup
                    border.width: 1
                    border.color: picker.theme.colors.line
                }

                contentItem: Row {
                    Repeater {
                        model: Emoji.tones

                        EmojiCell {
                            required property int index
                            required property string modelData

                            function choose() {
                                picker.store.tone = index
                                tones.close()
                            }

                            theme: picker.theme
                            emoji: "✋" + modelData
                            chosen: picker.store.tone === index
                            current: activeFocus
                            activeFocusOnTab: true
                            focus: chosen
                            name: ["No", "Light", "Medium light", "Medium", "Medium dark", "Dark"][index] + " skin tone"
                            onClicked: choose()
                            Keys.onReturnPressed: choose()
                            Keys.onSpacePressed: choose()
                            KeyNavigation.left: index > 0 ? parent.children[index - 1] : null
                            KeyNavigation.right: index < 5 ? parent.children[index + 1] : null
                        }
                    }
                }
            }
        }

        PillButton {
            theme: picker.theme
            visible: picker.canEditBar
            display: T.AbstractButton.TextBesideIcon
            text: picker.editing ? "Done" : "Edit bar"
            icon.name: picker.editing ? "dialog-ok" : "document-edit"
            fill: picker.editing ? picker.theme.colors.selected : "transparent"
            ink: picker.editing ? picker.theme.colors.selectedInk : picker.theme.colors.text
            onClicked: picker.editing = !picker.editing
        }
    }

    EmojiBarEditor {
        Layout.fillWidth: true
        store: picker.store
        theme: picker.theme
        maxHeight: picker.height / 4
        visible: picker.editing
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 0
        // A low window needs the room for the list.
        visible: !picker.searching && !(picker.editing && picker.height < Kirigami.Units.gridUnit * 21)

        Repeater {
            model: picker.tabs

            EmojiCell {
                required property int index
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
                theme: picker.theme
                emoji: modelData.icon
                name: modelData.name
                chosen: list.group === index
                current: activeFocus
                activeFocusOnTab: true
                onClicked: list.showGroup(index)
                Keys.onReturnPressed: list.showGroup(index)
                Keys.onSpacePressed: list.showGroup(index)

                Tip {
                    theme: picker.theme
                    text: parent.name
                    shown: parent.hovered
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: picker.theme.colors.line
    }

    EmojiGrid {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        theme: picker.theme
        rows: picker.rows
        perRow: picker.perRow
        tone: picker.store.tone
        marked: picker.editing ? picker.store.split(picker.store.bar) : []
        onChosen: entry => picker.choose(entry)
        onLeftAtTop: picker.field.forceActiveFocus()
        onTyped: text => {
            picker.field.forceActiveFocus()
            picker.field.insert(picker.field.length, text)
        }

        T.ScrollBar.vertical: ThinScrollBar {
            theme: picker.theme
        }
        Kirigami.WheelHandler {
            target: list
        }

        EmptyNote {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            theme: picker.theme
            visible: picker.searching && picker.rows.length === 0
            text: "No emoji found"
        }
    }

    Text {
        Layout.fillWidth: true
        text: list.name
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font: picker.theme.captionFont
        color: picker.theme.colors.subtleText
    }
}
