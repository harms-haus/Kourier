import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// Where a message is written, with the files and the quote that go with it.
ColumnLayout {
    id: composer

    // The main window, which owns the text and sends it.
    required property var app
    required property ListModel attachments

    signal attachRequested()

    function focusField() {
        sendField.forceActiveFocus()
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

    RowLayout {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        Controls.RoundButton {
            icon.name: "list-add"
            Layout.alignment: Qt.AlignBottom
            onClicked: composer.attachRequested()
            Controls.ToolTip.text: "Add media"
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        Controls.ScrollView {
            Layout.fillWidth: true
            Layout.maximumHeight: Kirigami.Units.gridUnit * 8

            Controls.TextArea {
                id: sendField
                placeholderText: composer.attachments.count > 0
                    ? "Add a caption…"
                    : "Type a message…"
                wrapMode: TextEdit.Wrap
                text: composer.app.outgoingText
                onTextChanged: {
                    composer.app.outgoingText = text
                    composer.app.noteTyping(text)
                }
                Keys.onEscapePressed: composer.app.cancelReply()
                Keys.onReturnPressed: function(event) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        // Shift+Enter: insert newline
                        event.accepted = false
                    } else {
                        // Enter: send message
                        event.accepted = true
                        composer.app.doSendMessage()
                    }
                }
            }
        }
        Controls.Button {
            icon.name: "document-send"
            text: "Send"
            Layout.alignment: Qt.AlignBottom
            enabled: composer.app.outgoingText.trim().length > 0 || composer.attachments.count > 0
            onClicked: {
                composer.app.doSendMessage()
                sendField.forceActiveFocus()
            }
        }
    }
}
