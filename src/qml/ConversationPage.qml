import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// The open conversation: its messages, and where to write the next one.
Kirigami.Page {
    id: page

    // The main window
    required property var app
    readonly property Theme theme: app.theme
    readonly property bool wide: app.pageStack.wideMode
    readonly property bool hasConversation: app.selectedConversationId.length > 0

    title: app.selectedConversationName.length > 0 ? app.selectedConversationName : "Messages"
    padding: wide ? theme.panelGap : 0
    leftPadding: 0
    background: Rectangle {
        color: page.theme.colors.background
    }

    Component.onCompleted: theme.paint(page)

    Rectangle {
        anchors.fill: parent
        radius: page.wide ? page.theme.panelRadius : 0
        color: page.theme.colors.panel

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            PanelHeader {
                Layout.fillWidth: true
                theme: page.theme
                title: page.title
                person: page.app.selectedPerson
                button.visible: !page.wide
                button.icon.name: "go-previous"
                button.text: "Back"
                button.onClicked: page.app.pageStack.goBack()
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                MessageListView {
                    id: messageList
                    anchors.fill: parent
                    anchors.bottomMargin: Kirigami.Units.smallSpacing
                    app: page.app
                    onPasteRequested: composer.paste()
                }

                // Older messages are on their way.
                Loader {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: Kirigami.Units.largeSpacing
                    active: page.app.messageListModel.loading_more
                    sourceComponent: Spinner {
                        theme: page.theme
                    }
                }

                PillButton {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: Kirigami.Units.largeSpacing
                    theme: page.theme
                    fill: page.theme.colors.selected
                    ink: page.theme.colors.selectedInk
                    icon.name: "go-down"
                    text: "Newest messages"
                    visible: !page.app.userAtBottom && messageList.visible && messageList.count > 0
                    onClicked: messageList.scrollToLatestMessage()
                }

                Loader {
                    anchors.centerIn: parent
                    active: page.app.messageListModel.loading
                    sourceComponent: Spinner {
                        theme: page.theme
                    }
                }

                EmptyNote {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    theme: page.theme
                    visible: !page.hasConversation && !page.app.messageListModel.loading
                    text: "Select a conversation"
                    explanation: "Choose a conversation from the list to view messages."
                    icon: "dialog-messages"
                }
            }

            Composer {
                id: composer
                Layout.fillWidth: true
                Layout.fillHeight: false
                app: page.app
                attachments: page.app.stagedAttachments
                visible: page.hasConversation && !page.app.messageListModel.loading
                onFileRequested: page.app.attachmentDialog.open()
                onGifChosen: url => page.app.attachmentDialog.stage(url)
                onEmojiRequested: anchor => page.app.emojiPopup.choose(anchor, emoji => {
                    page.app.emojiStore.noteUsed(emoji)
                    composer.insert(emoji)
                }, { alignRight: true, staysOpen: true })

                Connections {
                    target: page.app
                    function onReplyStarted() {
                        composer.focusField()
                    }
                }
            }
        }
    }
}
