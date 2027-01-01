import QtCore
import QtQuick
import org.kde.kirigami as Kirigami
import org.kourier
import Qt.labs.platform as Platform
import "text.js" as TextTools

Kirigami.ApplicationWindow {
    id: root

    property bool actuallyQuit: false
    property bool startBackground: Qt.application.arguments.indexOf("--background") !== -1 || Qt.application.arguments.indexOf("--invisible") !== -1

    visible: false
    onClosing: function(close) {
        if (!actuallyQuit) {
            close.accepted = false
            root.visible = false
        }
    }

    // Whether the user can see the open conversation. A narrow window shows one page.
    // Nothing may be marked as read without this.
    readonly property bool viewingConversation: active && !userActivity.away && selectedConversationId.length > 0
        && (pageStack.wideMode || pageStack.currentIndex === 1)

    onViewingConversationChanged: {
        if (viewingConversation) {
            root.markOpenConversationRead()
        }
    }

    // Leaving the computer without closing the window must not hide new messages from the
    // phone, which stays quiet about what was read here.
    readonly property int awayAfterMs: 5 * 60 * 1000
    readonly property UserActivity userActivity: UserActivity {
        onAwayChanged: {
            if (away) {
                root.messageListModel.cancel_marking_read()
            }
        }
    }

    readonly property TrayIcon trayIcon: TrayIcon {
        app: root
    }

    title: selectedConversationName.length > 0 ? selectedConversationName + " — Kourier" : "Kourier"

    color: theme.colors.background

    minimumWidth: Kirigami.Units.gridUnit * 20
    minimumHeight: Kirigami.Units.gridUnit * 20
    width: Kirigami.Units.gridUnit * 55
    height: Kirigami.Units.gridUnit * 35

    wideScreen: width > Kirigami.Units.gridUnit * 45

    readonly property AppState appState: AppState {}
    readonly property ConversationList conversationList: ConversationList {}
    readonly property MessageList messageListModel: MessageList {
        link_previews: root.settings.linkPreviews
        onLink_previewsChanged: {
            if (!link_previews) {
                stop_link_previews()
            }
        }
    }

    readonly property Settings settings: Settings {
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kourierrc"
        property bool linkPreviews: true
        // "google" or "system", see Theme.qml
        property string colors: "google"
    }

    readonly property Theme theme: Theme {
        choice: root.settings.colors
    }

    property string selectedConversationId: ""
    property string selectedConversationName: ""
    // { picture, colour, isGroup } for the header, or null
    property var selectedPerson: null
    property string outgoingText: ""
    // The message being answered
    property string replyId: ""
    property string replyName: ""
    property string replyText: ""
    // Unsent text by conversation id
    property var drafts: ({})
    property string pendingConversationFilter: ""
    property bool userAtBottom: true

    // ── Staged attachments model ───────────────────────────────────
    property ListModel stagedAttachments: ListModel {
        id: stagedAttachments
    }

    readonly property Pasteboard pasteboard: Pasteboard {
        onAdded: url => attachmentDialog.stage(url)
        onFailed: text => root.notify(text, "long")
    }

    function unstage(index) {
        const url = stagedAttachments.get(index).fileUrl
        stagedAttachments.remove(index)
        root.pasteboard.discard(url)
    }

    // No file may go to another conversation, also none that is still being pasted.
    function unstageAll() {
        root.pasteboard.cancel()
        while (stagedAttachments.count > 0) {
            root.unstage(0)
        }
    }

    function markOpenConversationRead() {
        root.messageListModel.mark_latest_as_read()
        root.conversationList.mark_conversation_read(root.selectedConversationId)
    }

    // `person` is what the header shows beside the name. See `ConversationItem`.
    function openConversation(id, name, person) {
        if (id !== root.selectedConversationId) {
            root.drafts[root.selectedConversationId] = root.outgoingText
            root.unstageAll()
            root.selectedConversationId = id
            root.userAtBottom = true
            root.cancelReply()
            const draft = root.drafts[id] || ""
            typingDebounce.stop()
            if (draft.length > 0) {
                // Bringing back a draft is not typing.
                typingDebounce.start()
            }
            root.outgoingText = draft
        }
        root.selectedConversationName = name
        root.selectedPerson = person || { picture: "", colour: "", isGroup: false }
        root.messageListModel.load(id)

        // Push the conversation page if not already shown
        if (root.pageStack.depth < 2) {
            root.pageStack.push(conversationPageComponent)
        }
        root.pageStack.currentIndex = 1
        if (root.viewingConversation) {
            root.conversationList.mark_conversation_read(id)
        }
    }

    // After a logout. Nothing typed may reach the next account.
    function closeConversation() {
        root.selectedConversationId = ""
        root.selectedConversationName = ""
        root.selectedPerson = null
        root.outgoingText = ""
        root.cancelReply()
        root.drafts = {}
        root.unstageAll()
        root.pendingConversationFilter = ""
        filterDebounce.stop()
        root.messageListModel.clear()
    }

    readonly property EmojiStore emojiStore: EmojiStore {}

    readonly property alias emojiPopup: emojiPopup
    readonly property alias mediaViewer: mediaViewer
    readonly property alias attachmentDialog: attachmentDialog

    EmojiPopup {
        id: emojiPopup
        store: root.emojiStore
        theme: root.theme
    }

    readonly property ReactionPicker reactionBar: ReactionPicker {
        theme: root.theme
        fullPicker: emojiPopup
        onPicked: (messageId, emoji) => root.react(messageId, emoji)
    }

    function react(messageId, emoji) {
        if (root.messageListModel.react(messageId, emoji)) {
            root.emojiStore.noteUsed(emoji)
        }
    }

    readonly property MessageMenu messageMenu: MessageMenu {
        app: root
        theme: root.theme
    }

    readonly property Notices notices: Notices {
        theme: root.theme
    }

    // `duration` is "short" or "long".
    function notify(text, duration) {
        root.notices.show(text, duration)
    }

    function replyTo(id, name, text) {
        root.replyId = id
        root.replyName = name
        root.replyText = text
        root.replyStarted()
    }
    signal replyStarted()

    function cancelReply() {
        root.replyId = ""
    }

    // At most one typing notice every 5 seconds
    function noteTyping(text) {
        if (text.trim().length > 0 && !typingDebounce.running) {
            root.messageListModel.send_typing()
            typingDebounce.start()
        }
    }

    // ── Helper: send current message ─────────────────────────────
    function doSendMessage() {
        const hasText = root.outgoingText.trim().length > 0;
        const hasMedia = stagedAttachments.count > 0;

        if (!hasText && !hasMedia) return;

        const body = root.outgoingText.trim();
        const convoId = root.selectedConversationId;

        if (hasMedia) {
            // Send each attachment individually; text goes with the last one
            while (stagedAttachments.count > 0) {
                const caption = stagedAttachments.count === 1 ? body : "";
                if (!root.messageListModel.send_media(stagedAttachments.get(0).fileUrl, caption, root.replyId)) {
                    return; // Keep the rest and the text, so that nothing typed is lost.
                }
                root.cancelReply(); // Only the first one is the answer.
                stagedAttachments.remove(0);
            }
            root.conversationList.update_preview(convoId, hasText ? "You: " + body : "You: Attachment");
        } else {
            root.messageListModel.send_message(body, root.replyId);
            root.conversationList.update_preview(convoId, "You: " + body);
        }

        root.outgoingText = "";
        root.cancelReply();
        typingDebounce.stop();
    }

    readonly property AppDrawer menu: AppDrawer {
        app: root
    }

    // ── pageStack configuration ──────────────────────────────────
    pageStack {
        initialPage: appState.logged_in ? conversationListComponent : welcomeComponent
        columnView.columnResizeMode: root.pageStack.wideMode
            ? Kirigami.ColumnView.DynamicColumns
            : Kirigami.ColumnView.SingleColumn
        // The line would also bring its own handle. Ours is `ColumnResizer`.
        columnView.separatorVisible: false
        // The pages have their own headers.
        globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    }

    Component.onCompleted: {
        conversationList.watch()
        messageListModel.watch()
        userActivity.watch(root.awayAfterMs)
        appState.initialize()
    }

    // ── Welcome / logged-out page ────────────────────────────────
    Component {
        id: welcomeComponent

        WelcomePage {
            app: root
            onLoginRequested: loginDialog.open()
        }
    }

    Component {
        id: conversationListComponent

        ConversationListPage {
            app: root
        }
    }

    Component {
        id: conversationPageComponent

        ConversationPage {
            app: root
        }
    }

    function searchConversations(text) {
        root.pendingConversationFilter = text
        filterDebounce.restart()
    }

    // ── Filter debounce timer ────────────────────────────────────
    Timer {
        id: filterDebounce
        interval: 150
        repeat: false
        onTriggered: root.conversationList.apply_filter(root.pendingConversationFilter)
    }

    // ── Typing indicator debounce timer ──────────────────────────
    Timer {
        id: typingDebounce
        interval: 5000
        repeat: false
    }

    // ── Login dialog ──
    LoginDialog {
        id: loginDialog
        appState: root.appState
        theme: root.theme
    }

    // ── Media viewer ──
    MediaViewer {
        id: mediaViewer
        app: root
    }

    // ── Attachment Dialog ──
    AttachmentDialog {
        id: attachmentDialog
        app: root
        attachments: stagedAttachments
    }

    // ── Connections ──────────────────────────────────────────────
    Connections {
        target: appState

        function onInitialized(loggedIn) {
            if (!loggedIn) {
                root.visible = true
            } else if (!startBackground) {
                root.visible = true
            }
        }

        function onLogged_inChanged() {
            if (appState.logged_in && loginDialog.visible) {
                loginDialog.close()
            }
            if (appState.logged_in) {
                // Replace the welcome page with conversation list
                root.pageStack.replace(conversationListComponent)
            } else {
                // Clear everything and show the welcome page
                root.pageStack.clear()
                root.pageStack.push(welcomeComponent)
                root.closeConversation()
                root.conversationList.clear()
            }
        }

        function onNotice(text) {
            root.notify(text, "long")
            if (!root.active) {
                trayIcon.showMessage("Kourier", TextTools.escapeHtml(text), Platform.SystemTrayIcon.Warning, 10000)
            }
        }
    }

    Connections {
        target: conversationList

        function onFailed(text) {
            root.notify(text, "long")
        }

        // The row of the open conversation tells its picture too, but it can be out of view.
        function onDataChanged() {
            const picture = conversationList.picture_of(root.selectedConversationId)
            if (root.selectedPerson && picture.length > 0 && picture !== root.selectedPerson.picture) {
                root.selectedPerson = Object.assign({}, root.selectedPerson, { picture: picture })
            }
        }

        function onNew_text(conversationId, name, preview) {
            if (!root.viewingConversation || conversationId !== root.selectedConversationId) {
                // The desktop shows the body as rich text.
                trayIcon.showMessage(name, TextTools.escapeHtml(preview), Platform.SystemTrayIcon.Information, 5000)
            }
        }
    }

    Connections {
        target: messageListModel

        function onFailed(text) {
            root.notify(text, "long")
        }

        function onMessage_arrived() {
            if (root.viewingConversation) {
                root.markOpenConversationRead()
            }
        }

        function onMedia_ready(url, mimeType) {
            mediaViewer.show(url, mimeType)
        }

        function onThumbnail_ready(fileUrl, thumbnailUrl) {
            for (let i = 0; i < stagedAttachments.count; i++) {
                if (stagedAttachments.get(i).fileUrl === fileUrl) {
                    stagedAttachments.setProperty(i, "thumbUrl", thumbnailUrl)
                }
            }
        }
    }
}
