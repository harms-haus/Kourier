import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import "emoji.js" as Emoji

// All emoji in one list, with a search and a tab for each group.
ColumnLayout {
    id: picker

    required property EmojiStore store
    // Offers to change the reaction bar.
    property bool canEditBar: false
    property bool editing: false

    readonly property int perRow: 8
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

        Kirigami.SearchField {
            id: field
            Layout.fillWidth: true
            placeholderText: "Search emoji…"
            // The window uses the shortcut for its own search.
            focusSequence: ""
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
            emoji: "✋" + Emoji.tones[picker.store.tone]
            name: "Skin tone"
            current: activeFocus
            activeFocusOnTab: true
            onClicked: tones.open()
            Keys.onReturnPressed: tones.open()
            Keys.onSpacePressed: tones.open()
            Controls.ToolTip.text: "Skin tone"
            Controls.ToolTip.visible: hovered && !tones.visible
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay

            Controls.Popup {
                id: tones
                y: parent.height
                x: parent.width - width
                padding: Kirigami.Units.smallSpacing

                focus: true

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

        Controls.ToolButton {
            visible: picker.canEditBar
            text: picker.editing ? "Done" : "Edit bar"
            icon.name: picker.editing ? "dialog-ok" : "document-edit"
            checkable: true
            checked: picker.editing
            onToggled: picker.editing = checked
        }
    }

    EmojiBarEditor {
        Layout.fillWidth: true
        store: picker.store
        maxHeight: picker.height / 4
        visible: picker.editing
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 0
        visible: !picker.searching

        Repeater {
            model: picker.tabs

            EmojiCell {
                required property int index
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
                emoji: modelData.icon
                name: modelData.name
                chosen: list.group === index
                current: activeFocus
                activeFocusOnTab: true
                onClicked: list.showGroup(index)
                Keys.onReturnPressed: list.showGroup(index)
                Keys.onSpacePressed: list.showGroup(index)
                Controls.ToolTip.text: modelData.name
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }

    Kirigami.Separator { Layout.fillWidth: true }

    Controls.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

        EmojiGrid {
            id: list
            rows: picker.rows
            perRow: picker.perRow
            tone: picker.store.tone
            marked: picker.editing ? picker.store.split(picker.store.bar) : []
            onChosen: entry => picker.choose(entry)
            onLeftAtTop: field.forceActiveFocus()
            onTyped: text => {
                field.forceActiveFocus()
                field.insert(field.length, text)
            }

            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: picker.searching && picker.rows.length === 0
                text: "No emoji found"
            }
        }
    }

    Controls.Label {
        Layout.fillWidth: true
        text: list.name
        elide: Text.ElideRight
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
    }
}
