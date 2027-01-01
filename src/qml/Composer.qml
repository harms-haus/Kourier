import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kourier

// Where a message is written, with the files and the quote that go with it.
ColumnLayout {
    id: composer

    // The main window, which owns the text and sends it.
    required property var app
    required property ListModel attachments
    readonly property Theme theme: app.theme

    property var gifs: GifSearch {}

    signal fileRequested()
    signal gifChosen(string url)
    signal emojiRequested(Item anchor)

    function focusField() {
        message.field.forceActiveFocus()
    }

    // Puts text at the cursor, in place of the selection.
    function insert(text) {
        message.field.remove(message.field.selectionStart, message.field.selectionEnd)
        message.field.insert(message.field.cursorPosition, text)
    }

    // From elsewhere in the conversation
    function paste() {
        focusField()
        message.paste(false)
    }

    function send() {
        if (app.pasteboard.busy) {
            return // The picture would stay behind.
        }
        drawer.close()
        app.doSendMessage()
        focusField()
    }

    // A GIF on its way must not end up in another conversation.
    Connections {
        target: composer.app
        function onSelectedConversationIdChanged() {
            drawer.close()
        }
    }

    spacing: 0

    Flow {
        Layout.fillWidth: true
        Layout.leftMargin: composer.theme.panelPadding
        Layout.rightMargin: composer.theme.panelPadding
        Layout.topMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing
        visible: composer.attachments.count > 0 || pasting.active

        Repeater {
            model: composer.attachments

            StagedFile {
                theme: composer.theme
                onRemoved: composer.app.unstage(index)
            }
        }
        // A pasted picture on its way
        Loader {
            id: pasting
            active: composer.app.pasteboard.busy
            sourceComponent: Item {
                implicitWidth: Kirigami.Units.gridUnit * 5
                implicitHeight: implicitWidth
                Spinner {
                    anchors.centerIn: parent
                    theme: composer.theme
                }
                RemoveButton {
                    theme: composer.theme
                    text: "Stop pasting"
                    onClicked: composer.app.pasteboard.cancel()
                }
            }
        }
    }

    // The message being answered
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: composer.theme.panelPadding
        Layout.rightMargin: composer.theme.panelPadding
        Layout.topMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing
        visible: composer.app.replyId.length > 0

        QuoteBlock {
            Layout.fillWidth: true
            theme: composer.theme
            color: composer.theme.colors.field
            name: "Replying to " + composer.app.replyName
            body: composer.app.replyText
        }
        PillButton {
            theme: composer.theme
            icon.name: "dialog-close"
            text: "Cancel reply"
            onClicked: composer.app.cancelReply()
        }
    }

    ComposerDrawer {
        id: drawer
        Layout.fillWidth: true
        Layout.leftMargin: composer.theme.panelPadding
        Layout.rightMargin: composer.theme.panelPadding
        Layout.topMargin: visible ? Kirigami.Units.largeSpacing : 0
        theme: composer.theme
        gifs: composer.gifs
        maxHeight: composer.app.height / 2
        onDismissed: {
            close()
            composer.focusField()
        }
        onFileRequested: {
            // The dialog gives the focus back to what had it, and the drawer is gone by then.
            composer.focusField()
            composer.fileRequested()
        }
        onGifChosen: url => {
            composer.gifChosen(url)
            composer.focusField()
        }
    }

    Rectangle {
        id: bar

        // The buttons keep this size and stay at the bottom while the text grows.
        readonly property real buttonSize: composer.theme.iconButton

        Layout.fillWidth: true
        Layout.margins: composer.theme.panelPadding
        Layout.topMargin: Kirigami.Units.largeSpacing
        implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: buttonSize / 2 + Kirigami.Units.smallSpacing
        color: composer.theme.colors.field
        // Only after a key moved here. The cursor shows it the rest of the time.
        border.width: message.field.activeFocus && [Qt.TabFocusReason, Qt.BacktabFocusReason].includes(message.field.focusReason)
            ? composer.theme.focusWidth : 0
        border.color: composer.theme.colors.accent

        RowLayout {
            id: row
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            PillButton {
                Layout.alignment: Qt.AlignBottom
                theme: composer.theme
                icon.name: drawer.page.length > 0 ? "dialog-close" : "list-add"
                text: drawer.page.length > 0 ? "Close" : "Add a file or GIF"
                onClicked: {
                    if (drawer.page.length > 0) {
                        drawer.dismissed()
                    } else {
                        drawer.open()
                    }
                }
            }

            MessageField {
                id: message
                Layout.fillWidth: true
                Layout.maximumHeight: Kirigami.Units.gridUnit * 8
                Layout.alignment: Qt.AlignVCenter
                theme: composer.theme
                pasteboard: composer.app.pasteboard
                field.placeholderText: composer.attachments.count > 0 ? "Add a caption…" : "Type a message…"
                field.text: composer.app.outgoingText
                field.onTextChanged: {
                    composer.app.outgoingText = field.text
                    composer.app.noteTyping(field.text)
                }
                onSubmitted: composer.send()
                Keys.onEscapePressed: {
                    if (drawer.page.length > 0) {
                        drawer.dismissed()
                    } else {
                        composer.app.cancelReply()
                    }
                }
            }

            PillButton {
                Layout.alignment: Qt.AlignBottom
                theme: composer.theme
                id: emojiButton
                icon.name: "smiley"
                text: "Emoji"
                onClicked: composer.emojiRequested(emojiButton)
            }

            PillButton {
                Layout.alignment: Qt.AlignBottom
                theme: composer.theme
                icon.name: "document-send"
                text: "Send"
                fill: enabled ? composer.theme.colors.accent : "transparent"
                ink: enabled ? composer.theme.colors.accentInk : composer.theme.colors.subtleText
                enabled: !pasting.active && (composer.app.outgoingText.trim().length > 0 || composer.attachments.count > 0)
                onClicked: composer.send()
            }
        }
    }
}
