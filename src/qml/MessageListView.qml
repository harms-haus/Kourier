import QtQuick
import QtQuick.Templates as T

// The messages of the open conversation, newest at the bottom.
ListView {
    id: messageList

    // The main window
    required property var app
    readonly property Theme theme: app.theme

    model: app.messageListModel
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    verticalLayoutDirection: ListView.BottomToTop
    reuseItems: false
    visible: !app.messageListModel.loading && app.selectedConversationId.length > 0

    // ── Keyboard ──
    // One stop for Tab. The arrow keys go from message to message, and Enter opens the menu.
    activeFocusOnTab: count > 0
    highlightFollowsCurrentItem: false
    Accessible.role: Accessible.List
    Accessible.name: "Messages"

    function goTo(row) {
        currentIndex = Math.max(0, Math.min(count - 1, row))
        positionViewAtIndex(currentIndex, ListView.Contain)
        app.userAtBottom = atYEnd
        maybeLoadMore()
    }

    // The one in the middle of the view is about a page away from those at its edges.
    function goByPage(direction) {
        const row = indexAt(width / 2, contentY + (direction > 0 ? 1 : height - 1))
        goTo(row >= 0 && row !== currentIndex ? row : currentIndex + direction * 5)
    }

    // A click on the text of a message gives the focus to that text. The keys then belong to that message.
    Connections {
        target: messageList.Window.window
        function onActiveFocusItemChanged() {
            messageList.followFocus()
        }
    }
    function followFocus() {
        const focused = Window.activeFocusItem
        let row = activeFocus ? focused : null
        while (row && row.parent !== contentItem) {
            row = row.parent
        }
        if (row instanceof MessageDelegate && row.index !== currentIndex) {
            currentIndex = row.index
            // The list gave the focus to the row.
            focused.forceActiveFocus(Qt.MouseFocusReason)
        }
    }

    onActiveFocusChanged: {
        followFocus()
        const item = currentItem
        if (activeFocus && (!item || item.y + item.height < contentY || item.y > contentY + height)) {
            currentIndex = Math.max(0, indexAt(width / 2, contentY + height - 1))
        }
    }
    Keys.onPressed: event => {
        event.accepted = true
        switch (event.key) {
        case Qt.Key_Up: goTo(currentIndex + 1); break
        case Qt.Key_Down: goTo(currentIndex - 1); break
        case Qt.Key_PageUp: goByPage(1); break
        case Qt.Key_PageDown: goByPage(-1); break
        case Qt.Key_Home: goTo(count - 1); break
        case Qt.Key_End: goTo(0); break
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
        case Qt.Key_Menu:
            if (currentItem) {
                currentItem.openMenu()
            }
            break
        default: event.accepted = false
        }
    }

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
        app.userAtBottom = true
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
        const row = app.messageListModel.row_of(id)
        if (row >= 0) {
            positionViewAtIndex(row, ListView.Center)
            app.userAtBottom = atYEnd
        }
    }

    function maybeLoadMore() {
        if (atYBeginning && !atYEnd && !_awaitingLoadMore && !_suppressLoadMore
                && count > 0 && !app.messageListModel.loading && visible) {
            _preLoadCount = count
            app.messageListModel.load_more()
            // False when there is nothing older
            _awaitingLoadMore = app.messageListModel.loading_more
        }
    }

    // ── BottomToTop coordinate mapping (empirically verified) ──
    // atYEnd     = visual BOTTOM (newest messages, contentY ≈ -height)
    // atYBeginning = visual TOP (oldest messages, contentY ≈ originY)

    // ── Bottom tracking ──
    // Only the user leaves the bottom. A new window size or a loaded picture moves the
    // contents too, and then the list has to find its way back.
    // Setting userAtBottom=TRUE here causes feedback loops with media loading.
    onContentYChanged: {
        if (!atYEnd && (moving || scrollBar.pressed)) {
            app.userAtBottom = false
        }
    }

    // userAtBottom=TRUE only on user-initiated scroll completion
    onMovementEnded: {
        app.userAtBottom = atYEnd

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
        if (count > 0 && app.userAtBottom && !_awaitingLoadMore) {
            scheduleScrollToLatest(3)
        }
        if (!app.messageListModel.loading && count > app.lastMessageCount) {
            app.statusVisibleIndex = 0
        }
        app.lastMessageCount = count
    }

    onContentHeightChanged: {
        if (app.userAtBottom && !_awaitingLoadMore && count > 0 && visible) {
            scheduleScrollToLatest(3)
        }
    }

    onHeightChanged: {
        if (app.userAtBottom && count > 0 && visible) {
            scheduleScrollToLatest(2)
        }
    }

    // One that is in memory is there at once, without loading.
    Connections {
        target: app
        function onSelectedConversationIdChanged() {
            // The motion belongs to the last conversation, and would leave the bottom of this one.
            messageList.cancelFlick()
            messageList.currentIndex = 0
            messageList.scheduleScrollToLatest(4)
        }
    }

    // When conversation loads, scroll to bottom and suppress load_more
    Connections {
        target: app.messageListModel
        function onLoading_moreChanged() {
            if (!app.messageListModel.loading_more) {
                messageList._awaitingLoadMore = false
            }
        }
        function onLoadingChanged() {
            if (!app.messageListModel.loading && messageList.count > 0) {
                messageList.currentIndex = 0
                app.userAtBottom = true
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
            // Moving the view also changes the height of the contents, which starts this timer just before
            // `userAtBottom` says that the user has left.
            if (!messageList.app.userAtBottom) {
                messageList._scrollToLatestAttemptsRemaining = 0
                return
            }
            messageList.scrollToLatestMessage()

            if (messageList._scrollToLatestAttemptsRemaining > 1) {
                messageList._scrollToLatestAttemptsRemaining -= 1
                scrollTimer.restart()
            } else {
                messageList._scrollToLatestAttemptsRemaining = 0
            }
        }
    }

    T.ScrollBar.vertical: ThinScrollBar {
        id: scrollBar
        theme: messageList.theme
    }

    delegate: MessageDelegate {
        app: messageList.app
        current: messageList.activeFocus && ListView.isCurrentItem
        onClicked: messageList.currentIndex = index
        onQuoteClicked: id => messageList.showMessage(id)
    }
}
