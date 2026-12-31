import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kourier

// Where a message is written, with the files and the quote that go with it.
ColumnLayout {
    id: composer

    // The main window, which owns the text and sends it.
    required property var app
    required property ListModel attachments

    property var gifs: GifSearch {}

    signal fileRequested()
    signal gifChosen(string url)
    signal emojiRequested(Item anchor)

    function focusField() {
        sendField.forceActiveFocus()
    }

    // Puts text at the cursor, in place of the selection.
    function insert(text) {
        sendField.remove(sendField.selectionStart, sendField.selectionEnd)
        sendField.insert(sendField.cursorPosition, text)
    }

    function send() {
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
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: composer.attachments.count > 0 ? Kirigami.Units.smallSpacing : 0
        spacing: Kirigami.Units.smallSpacing
        visible: composer.attachments.count > 0

        Repeater {
            model: composer.attachments

            Rectangle {
                id: thumbContainer
                required property int index
                required property string fileUrl
                required property string thumbUrl

                readonly property bool isVideoFile: {
                    const lower = thumbContainer.fileUrl.toLowerCase()
                    return lower.endsWith(".mp4") || lower.endsWith(".webm")
                        || lower.endsWith(".3gp") || lower.endsWith(".3g2")
                }

                width: Kirigami.Units.gridUnit * 5
                height: Kirigami.Units.gridUnit * 5
                radius: Kirigami.Units.smallSpacing
                color: Kirigami.Theme.alternateBackgroundColor
                clip: true

                // Image thumbnail
                SafeImage {
                    anchors.fill: parent
                    source: thumbContainer.isVideoFile ? thumbContainer.thumbUrl : thumbContainer.fileUrl
                    crop: true
                    bound: 200
                    visible: source.toString().length > 0
                }

                // Video play button overlay
                Item {
                    anchors.fill: parent
                    visible: thumbContainer.isVideoFile

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.3)
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.medium
                        height: Kirigami.Units.iconSizes.medium
                        source: "media-playback-start"
                        color: "white"
                    }
                }

                // Semi-transparent scrim behind the X
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    width: Kirigami.Units.gridUnit * 1.5
                    height: Kirigami.Units.gridUnit * 1.5
                    radius: width / 2
                    color: Qt.rgba(0, 0, 0, 0.55)

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Kirigami.Units.iconSizes.small
                        height: Kirigami.Units.iconSizes.small
                        source: "dialog-close"
                        color: "white"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: composer.attachments.remove(thumbContainer.index)
                    }
                }
            }
        }
    }

    // The message being answered
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: Kirigami.Units.smallSpacing
        visible: composer.app.replyId.length > 0

        QuoteBlock {
            Layout.fillWidth: true
            name: "Replying to " + composer.app.replyName
            body: composer.app.replyText
        }
        Controls.ToolButton {
            icon.name: "dialog-close"
            text: "Cancel reply"
            display: Controls.AbstractButton.IconOnly
            onClicked: composer.app.cancelReply()
        }
    }

    ComposerDrawer {
        id: drawer
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: visible ? Kirigami.Units.largeSpacing : 0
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
        readonly property real buttonSize: Kirigami.Units.gridUnit * 2

        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.largeSpacing
        implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: buttonSize / 2 + Kirigami.Units.smallSpacing
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        Kirigami.Theme.inherit: false
        color: Kirigami.Theme.backgroundColor
        border.color: sendField.activeFocus
            ? Kirigami.Theme.highlightColor
            : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)

        RowLayout {
            id: row
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            ComposerButton {
                size: bar.buttonSize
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

            Controls.ScrollView {
                Layout.fillWidth: true
                Layout.maximumHeight: Kirigami.Units.gridUnit * 8
                Layout.alignment: Qt.AlignVCenter

                Controls.TextArea {
                    id: sendField
                    background: null
                    leftPadding: 0
                    rightPadding: 0
                    // An emoji from the picker replaces it.
                    persistentSelection: true
                    placeholderText: composer.attachments.count > 0
                        ? "Add a caption…"
                        : "Type a message…"
                    wrapMode: TextEdit.Wrap
                    text: composer.app.outgoingText
                    onTextChanged: {
                        composer.app.outgoingText = text
                        composer.app.noteTyping(text)
                    }
                    Keys.onEscapePressed: {
                        if (drawer.page.length > 0) {
                            drawer.dismissed()
                        } else {
                            composer.app.cancelReply()
                        }
                    }
                    Keys.onReturnPressed: event => enter(event)
                    Keys.onEnterPressed: event => enter(event)

                    // Sends. With Shift it starts a new line.
                    function enter(event) {
                        event.accepted = !(event.modifiers & Qt.ShiftModifier)
                        if (event.accepted) {
                            composer.send()
                        }
                    }
                }
            }

            ComposerButton {
                id: emojiButton
                size: bar.buttonSize
                icon.name: "smiley"
                text: "Emoji"
                onClicked: composer.emojiRequested(emojiButton)
            }

            ComposerButton {
                size: bar.buttonSize
                icon.name: "document-send"
                text: "Send"
                accent: true
                enabled: composer.app.outgoingText.trim().length > 0 || composer.attachments.count > 0
                onClicked: composer.send()
            }
        }
    }
}
