import QtQuick
import QtTest

// Pictures of people arrive after the lists are shown.
WindowCase {
    name: "Pictures"

    readonly property string picture: Qt.resolvedUrl("files/wide.png").toString()

    function badgeIn(item) {
        return find(item, child => child.isGroup !== undefined && child.picture !== undefined && child.hasInitials !== undefined)
    }

    function headerBadge() {
        return find(win.pageStack.get(1), item => item.isGroup !== undefined && item.picture !== undefined
            && item.hasInitials !== undefined && !isIn(item, messages))
    }

    function shows(badge) {
        tryVerify(() => badge().picture === picture)
        tryVerify(() => find(badge(), item => item.decodedWidth > 0) !== null)
    }

    function test_a_picture_reaches_the_list_and_the_header_data() {
        return [{ tag: "row in view", scrolled: false }, { tag: "row out of view", scrolled: true }]
    }

    function test_a_picture_reaches_the_list_and_the_header(data) {
        compare(headerBadge().picture, "")
        if (data.scrolled) {
            conversations.positionViewAtEnd()
            wait(50)
            compare(conversations.itemAtIndex(0), null)
        }
        win.conversationList.setProperty(0, "avatar_url", picture)
        shows(headerBadge)
        conversations.positionViewAtBeginning()
        shows(() => badgeIn(conversations.itemAtIndex(0)))
    }

    function test_a_picture_reaches_the_messages_of_a_group() {
        win.messageListModel.setProperty(2, "avatar_url", picture)
        shows(() => badgeIn(messages.itemAtIndex(2)))
        compare(badgeIn(messages.itemAtIndex(3)).picture, "")
    }
}
