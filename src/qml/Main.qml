import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import QtQuick.Dialogs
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

    minimumWidth: Kirigami.Units.gridUnit * 25
    minimumHeight: Kirigami.Units.gridUnit * 20
    width: Kirigami.Units.gridUnit * 55
    height: Kirigami.Units.gridUnit * 35

    wideScreen: width > Kirigami.Units.gridUnit * 45

    readonly property AppState appState: AppState {}
    readonly property ConversationList conversationList: ConversationList {}
    readonly property MessageList messageListModel: MessageList {
        link_previews: settings.linkPreviews
        onLink_previewsChanged: {
            if (!link_previews) {
                stop_link_previews()
            }
        }
    }

    Settings {
        id: settings
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kourierrc"
        property bool linkPreviews: true
    }

    property string selectedConversationId: ""
    property string selectedConversationName: ""
    property string outgoingText: ""
    // The message being answered
    property string replyId: ""
    property string replyName: ""
    property string replyText: ""
    // Unsent text by conversation id
    property var drafts: ({})
    property int statusVisibleIndex: -1
    property int lastMessageCount: 0
    property string pendingConversationFilter: ""
    property bool userAtBottom: true

    // ── Staged attachments model ───────────────────────────────────
    property ListModel stagedAttachments: ListModel {
        id: stagedAttachments
    }

    function markOpenConversationRead() {
        root.messageListModel.mark_latest_as_read()
        root.conversationList.mark_conversation_read(root.selectedConversationId)
    }

    function openConversation(id, name) {
        if (id !== root.selectedConversationId) {
            root.drafts[root.selectedConversationId] = root.outgoingText
            stagedAttachments.clear()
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
        root.statusVisibleIndex = -1
        root.lastMessageCount = 0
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
        root.outgoingText = ""
        root.cancelReply()
        root.drafts = {}
        stagedAttachments.clear()
        root.pendingConversationFilter = ""
        filterDebounce.stop()
        root.messageListModel.clear()
    }

    readonly property EmojiStore emojiStore: EmojiStore {}

    EmojiPopup {
        id: emojiPopup
        store: root.emojiStore
    }

    readonly property ReactionPicker reactionBar: ReactionPicker {
        fullPicker: emojiPopup
        onPicked: (messageId, emoji) => root.react(messageId, emoji)
    }

    function react(messageId, emoji) {
        if (root.messageListModel.react(messageId, emoji)) {
            root.emojiStore.noteUsed(emoji)
        }
    }

    // Kirigami shows notifications as rich text, and an error can quote a server.
    function notify(text, duration) {
        root.showPassiveNotification(text.replace(/</g, "\u2039"), duration)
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

    // ── Global Drawer ────────────────────────────────────────────
    globalDrawer: Kirigami.GlobalDrawer {
        id: globalDrawer
        
        // The drawer needs at least one action or it might refuse to open
        actions: [
            Kirigami.Action {
                text: "Kourier"
                enabled: false
            }
        ]

        footer: ColumnLayout {
            spacing: 0
            
            Kirigami.Separator {
                Layout.fillWidth: true
            }

            Controls.ItemDelegate {
                Layout.fillWidth: true
                text: "Refresh"
                icon.name: "view-refresh"
                onClicked: {
                    globalDrawer.close()
                    root.appState.activate()
                }
            }
            Controls.CheckDelegate {
                Layout.fillWidth: true
                text: "Link previews"
                icon.name: "link"
                checked: settings.linkPreviews
                onToggled: settings.linkPreviews = checked
                Controls.ToolTip.text: "Kourier contacts each linked site when a message with a link is on screen."
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            Controls.ItemDelegate {
                Layout.fillWidth: true
                text: "Clear Cache"
                icon.name: "edit-clear"
                onClicked: {
                    globalDrawer.close()
                    root.appState.clear_cache()
                    root.showPassiveNotification("Cache cleared", "short")
                }
            }
            Controls.ItemDelegate {
                Layout.fillWidth: true
                text: "Log out"
                icon.name: "system-log-out"
                onClicked: {
                    globalDrawer.close()
                    root.closeConversation()
                    root.appState.logout()
                }
            }
        }
    }

    // ── pageStack configuration ──────────────────────────────────
    pageStack {
        initialPage: appState.logged_in ? conversationListComponent : welcomeComponent
        columnView.columnResizeMode: root.pageStack.wideMode
            ? Kirigami.ColumnView.DynamicColumns
            : Kirigami.ColumnView.SingleColumn
        globalToolBar {
            style: Kirigami.ApplicationHeaderStyle.ToolBar
            canContainHandles: true
            showNavigationButtons: root.pageStack.currentIndex > 0
                ? Kirigami.ApplicationHeaderStyle.ShowBackButton
                : 0
        }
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

        Kirigami.Page {
            title: "Welcome"

            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 4

                icon.source: "qrc:/svg/kourier.svg"
                text: "Welcome to Kourier"
                explanation: "An unofficial native KDE client for Google Messages."

                helpfulAction: Kirigami.Action {
                    icon.name: "system-log-in"
                    text: "Log in"
                    enabled: !appState.login_in_progress
                    onTriggered: loginDialog.open()
                }
            }
        }
    }

    // ── Conversation list page ───────────────────────────────────
    Component {
        id: conversationListComponent

        Kirigami.Page {
            id: conversationListPage
            title: "Conversations"
            padding: 0

            Kirigami.ColumnView.minimumWidth: Kirigami.Units.gridUnit * 16
            Kirigami.ColumnView.maximumWidth: Kirigami.Units.gridUnit * 26
            Kirigami.ColumnView.preferredWidth: Kirigami.Units.gridUnit * 22
            Kirigami.ColumnView.interactiveResizeEnabled: true

            // Search bar in the header
            header: ColumnLayout {
                spacing: 0

                Controls.ToolBar {
                    Layout.fillWidth: true
                    contentItem: Kirigami.SearchField {
                        placeholderText: "Search conversations…"
                        onTextChanged: {
                            root.pendingConversationFilter = text
                            filterDebounce.restart()
                        }
                    }
                }

                Controls.Label {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    text: root.appState.connection_status
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.neutralTextColor
                    visible: text.length > 0
                }
            }

            // Conversation list
            Controls.ScrollView {
                anchors.fill: parent

                ListView {
                    id: conversationListView

                    model: root.conversationList
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    topMargin: Math.round(Kirigami.Units.smallSpacing / 2)
                    reuseItems: true

                    onAtYEndChanged: {
                        if (atYEnd && count > 0 && !root.conversationList.loading) {
                            root.conversationList.load_more()
                        }
                    }

                    delegate: ConversationItem {
                        width: conversationListView.width
                        highlighted: conversation_id === root.selectedConversationId
                        onClicked: root.openConversation(conversation_id, name)
                    }

                    Kirigami.PlaceholderMessage {
                        anchors.centerIn: parent
                        width: parent.width - Kirigami.Units.gridUnit * 4
                        visible: conversationListView.count === 0 && !root.conversationList.loading
                        text: root.pendingConversationFilter.length > 0
                            ? "No conversations found"
                            : "No conversations yet"
                        icon.name: "dialog-messages"
                    }

                    Controls.BusyIndicator {
                        anchors.centerIn: parent
                        running: root.conversationList.loading && conversationListView.count === 0
                        visible: running
                    }
                }
            }
        }
    }

    // ── Conversation / message page ──────────────────────────────
    Component {
        id: conversationPageComponent

        Kirigami.Page {
            id: conversationPage
            title: root.selectedConversationName.length > 0
                ? root.selectedConversationName
                : "Messages"
            padding: 0

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Message list area
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: messageList

                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        anchors.rightMargin: Kirigami.Units.largeSpacing + Kirigami.Units.gridUnit
                        model: root.messageListModel
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        verticalLayoutDirection: ListView.BottomToTop
                        spacing: Kirigami.Units.mediumSpacing
                        reuseItems: false
                        visible: !root.messageListModel.loading && root.selectedConversationId.length > 0

                        // ── Load-more state ──
                        property int _preLoadCount: 0
                        property bool _awaitingLoadMore: false
                        property bool _suppressLoadMore: false
                        property int _scrollToLatestAttemptsRemaining: 0

                        function scrollToLatestMessage() {
                            if (count <= 0) {
                                return
                            }

                            forceLayout()
                            positionViewAtBeginning()
                            positionViewAtIndex(0, ListView.End)
                            root.userAtBottom = true
                        }

                        function scheduleScrollToLatest(attempts) {
                            if (count <= 0 || !visible) {
                                return
                            }

                            const retryCount = attempts === undefined ? 1 : attempts
                            _scrollToLatestAttemptsRemaining = Math.max(
                                _scrollToLatestAttemptsRemaining,
                                retryCount
                            )
                            scrollTimer.restart()
                        }

                        function showMessage(id) {
                            const row = root.messageListModel.row_of(id)
                            if (row >= 0) {
                                positionViewAtIndex(row, ListView.Center)
                                root.userAtBottom = atYEnd
                            }
                        }

                        function maybeLoadMore() {
                            if (atYBeginning && !atYEnd && !_awaitingLoadMore && !_suppressLoadMore
                                    && count > 0 && !root.messageListModel.loading && visible) {
                                _preLoadCount = count
                                root.messageListModel.load_more()
                                // False when there is nothing older
                                _awaitingLoadMore = root.messageListModel.loading_more
                            }
                        }

                        // ── BottomToTop coordinate mapping (empirically verified) ──
                        // atYEnd     = visual BOTTOM (newest messages, contentY ≈ -height)
                        // atYBeginning = visual TOP (oldest messages, contentY ≈ originY)

                        // ── Bottom tracking ──
                        // Only set userAtBottom=FALSE here (safe: just shows button).
                        // Setting TRUE from contentY changes causes feedback loops with media loading.
                        onContentYChanged: {
                            if (!atYEnd) {
                                root.userAtBottom = false
                            }
                        }

                        // userAtBottom=TRUE only on user-initiated scroll completion
                        onMovementEnded: {
                            root.userAtBottom = atYEnd

                            // Trigger load_more when scrolled to visual top (oldest messages)
                            maybeLoadMore()
                        }

                        onCountChanged: {
                            // After load_more: Qt preserves viewport for appended items
                            // via begin_insert_rows, so we just clear the flag
                            if (_awaitingLoadMore && count > _preLoadCount && _preLoadCount > 0) {
                                _awaitingLoadMore = false
                                _preLoadCount = 0
                                return
                            }

                            // Auto-scroll for new incoming messages only if at bottom
                            if (count > 0 && root.userAtBottom && !_awaitingLoadMore) {
                                scheduleScrollToLatest(3)
                            }
                            if (!root.messageListModel.loading && count > root.lastMessageCount) {
                                root.statusVisibleIndex = 0
                            }
                            root.lastMessageCount = count
                        }

                        onContentHeightChanged: {
                            if (root.userAtBottom && !_awaitingLoadMore && count > 0 && visible) {
                                scheduleScrollToLatest(3)
                            }
                        }

                        onHeightChanged: {
                            if (root.userAtBottom && count > 0 && visible) {
                                scheduleScrollToLatest(2)
                            }
                        }

                        // When conversation loads, scroll to bottom and suppress load_more
                        Connections {
                            target: root.messageListModel
                            function onLoading_moreChanged() {
                                if (!root.messageListModel.loading_more) {
                                    messageList._awaitingLoadMore = false
                                }
                            }
                            function onLoadingChanged() {
                                if (!root.messageListModel.loading && messageList.count > 0) {
                                    root.userAtBottom = true
                                    messageList._awaitingLoadMore = false
                                    messageList._suppressLoadMore = true
                                    suppressTimer.restart()
                                    messageList.scheduleScrollToLatest(4)
                                }
                            }
                        }

                        // Suppress load_more for 1s after conversation load
                        Timer {
                            id: suppressTimer
                            interval: 1000
                            onTriggered: messageList._suppressLoadMore = false
                        }

                        Timer {
                            id: scrollTimer
                            interval: 16
                            repeat: false
                            onTriggered: {
                                messageList.scrollToLatestMessage()

                                if (messageList._scrollToLatestAttemptsRemaining > 1) {
                                    messageList._scrollToLatestAttemptsRemaining -= 1
                                    scrollTimer.restart()
                                } else {
                                    messageList._scrollToLatestAttemptsRemaining = 0
                                }
                            }
                        }

                        Controls.ScrollBar.vertical: Controls.ScrollBar {
                            policy: Controls.ScrollBar.AsNeeded
                        }

                        delegate: MessageDelegate {
                            onQuoteClicked: id => messageList.showMessage(id)
                        }
                    }

                    // Loading indicator for older messages
                    Controls.BusyIndicator {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.topMargin: Kirigami.Units.largeSpacing
                        running: root.messageListModel.loading_more
                        visible: running
                        z: 1
                    }

                    // Jump-to-bottom button
                    Controls.RoundButton {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: Kirigami.Units.largeSpacing
                        icon.name: "go-down"
                        visible: !root.userAtBottom && messageList.visible && messageList.count > 0
                        onClicked: {
                            messageList.scrollToLatestMessage()
                        }
                        z: 1
                    }

                    Controls.BusyIndicator {
                        anchors.centerIn: parent
                        running: root.messageListModel.loading
                        visible: running
                    }

                    Kirigami.PlaceholderMessage {
                        anchors.centerIn: parent
                        width: parent.width - Kirigami.Units.gridUnit * 4
                        visible: root.selectedConversationId.length === 0 && !root.messageListModel.loading
                        text: "Select a conversation"
                        explanation: "Choose a conversation from the list to view messages."
                        icon.name: "dialog-messages"
                    }
                }

                // Separator above the send bar
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: root.selectedConversationId.length > 0
                }

                Composer {
                    id: composer
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    app: root
                    attachments: stagedAttachments
                    visible: root.selectedConversationId.length > 0 && !root.messageListModel.loading
                    onAttachRequested: attachmentDialog.open()

                    Connections {
                        target: root
                        function onReplyStarted() {
                            composer.focusField()
                        }
                    }
                }
            }
        }
    }

    // ── Message bubble delegate extracted to MessageDelegate.qml ──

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
    }

    // ── Media Viewer Dialog ──
    MediaViewerDialog {
        id: mediaViewerDialog
    }

    // ── Attachment Dialog ──
    FileDialog {
        id: attachmentDialog
        title: "Select Attachment"
        nameFilters: ["All media (*.png *.jpg *.jpeg *.gif *.webp *.mp4 *.webm *.3gp)", "Images (*.png *.jpg *.jpeg *.gif *.webp)", "Videos (*.mp4 *.webm *.3gp)", "All files (*)"]
        onAccepted: {
            const url = String(attachmentDialog.selectedFile || attachmentDialog.currentFile);
            if (url.length > 0) {
                // Check file size via Rust FFI (fs::metadata — instant, no file read)
                const maxBytes = 100 * 1024 * 1024; // 100 MB RCS limit
                const size = root.messageListModel.get_file_size(url);
                if (size < 0) {
                    root.showPassiveNotification("Could not read file info", "short");
                    return;
                }
                if (size > maxBytes) {
                    const sizeMB = (size / 1048576).toFixed(1);
                    root.showPassiveNotification(
                        `File too large: ${sizeMB} MB (RCS limit is 100 MB)`,
                        "long"
                    );
                    return;
                }

                stagedAttachments.append({ fileUrl: url, thumbUrl: "" });
                const lower = url.toLowerCase();
                if (lower.endsWith(".mp4") || lower.endsWith(".webm") || lower.endsWith(".3gp") || lower.endsWith(".3g2")) {
                    root.messageListModel.request_thumbnail(url);
                }
            }
        }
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
            mediaViewerDialog.show(url, mimeType)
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
