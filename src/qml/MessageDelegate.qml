import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "text.js" as TextTools

// One message, with what belongs to it. There are many of these, so anything that most messages do not
// have is in a Loader.
Item {
    id: messageDelegate

    // The main window
    required property var app
    readonly property Theme theme: app.theme

    required property int index
    required property string body
    required property bool from_me
    required property string time
    required property string status
    required property string section_date
    required property string media_url
    required property bool is_media
    required property string avatar_url
    required property bool is_info
    required property int transport_type
    required property string mime_type
    required property string message_id
    required property string thumbnail_url
    required property string media_state
    required property bool is_local
    required property int media_width
    required property int media_height

    required property bool is_start_of_day
    required property string sender_name
    required property string sender_colour
    required property bool shows_sender
    required property string reactions
    required property string reply_to
    required property string reply_name
    required property string reply_text
    required property string link_url
    required property string link_host
    required property string link_title
    required property string link_text
    required property string link_image
    // Among the messages of one person in a row: "alone", "first", "middle" or "last"
    required property string group_place

    // Of my messages, the last one that got as far as its status says
    required property bool shows_status

    // The ring is here. Only the keyboard moves it.
    property bool current: false

    signal quoteClicked(string id)

    Accessible.role: Accessible.ListItem
    Accessible.name: {
        const content = [is_media ? isVideo ? "Video" : media_state === "refused" ? "Picture that cannot be shown" : "Picture" : "", body].filter(part => part.length > 0).join(", ")
        const parts = is_info ? [content] : [from_me ? "You" : sender_name, content, time, deliveryShown]
        return parts.filter(part => part.length > 0).join(", ")
    }

    // Asked for only once the message is near the screen.
    Component.onCompleted: app.messageListModel.request_link_preview(message_id)
    onBodyChanged: app.messageListModel.request_link_preview(message_id)

    Connections {
        target: messageDelegate.app.messageListModel
        function onLink_previewsChanged() {
            messageDelegate.app.messageListModel.request_link_preview(messageDelegate.message_id)
        }
    }

    // SMS has neither reactions nor replies, and a local message has no id to refer to.
    readonly property bool canAnswer: transport_type === 4 && !is_local && !is_info
    readonly property bool canDelete: (from_me || is_local) && !is_info
    readonly property bool isFailed: status === "failed"
    readonly property string deliveryShown: isFailed || shows_status ? TextTools.deliveryName(status) : ""
    // 1=SMS, 2=Downloaded MMS, 3=Undownloaded MMS
    readonly property bool isSms: transport_type >= 1 && transport_type <= 3
    readonly property bool isVideo: mime_type.startsWith("video/")
    readonly property bool startsGroup: group_place === "alone" || group_place === "first"
    readonly property bool endsGroup: group_place === "alone" || group_place === "last"

    readonly property color surface: isFailed ? theme.colors.failed
        : !from_me ? theme.colors.received
        : isSms ? theme.colors.sentSms : theme.colors.sent
    readonly property color ink: isFailed ? theme.colors.failedInk
        : !from_me ? theme.colors.text
        : isSms ? theme.colors.sentSmsInk : theme.colors.sentInk
    // How far the reactions and the circle reach into the bubble. The text ends above that.
    readonly property real hang: theme.textPadding
    // Where bubbles start, beside the pictures of the senders
    readonly property real indent: from_me ? 0 : theme.smallAvatar + Kirigami.Units.largeSpacing

    function reply() {
        const text = body.length > 0 ? body : isVideo ? "Video" : "Picture"
        app.replyTo(message_id, sender_name, text)
    }

    function chooseReaction(item, spot) {
        app.reactionBar.showFor(message_id, bubble, from_me, item, spot)
    }

    // With the keyboard
    function openMenu() {
        if (!is_info) {
            app.messageMenu.openFor(messageDelegate, bubble, Kirigami.Units.gridUnit, Math.min(bubble.height, Kirigami.Units.gridUnit * 2))
        }
    }

    width: ListView.view ? ListView.view.width : 0
    height: messageCol.y + messageCol.implicitHeight

    // Inline components do not see the ids of this file.
    component Caption: Text {
        required property Theme theme
        textFormat: Text.PlainText
        font: theme.captionFont
        color: theme.colors.subtleText
    }

    component FocusMark: Rectangle {
        required property Theme theme
        anchors.fill: parent
        anchors.margins: -theme.focusWidth - 1
        color: "transparent"
        radius: theme.bubbleRadius + theme.focusWidth + 1
        border.width: theme.focusWidth
        border.color: theme.colors.accent
    }

    ColumnLayout {
        id: messageCol
        x: messageDelegate.theme.panelPadding
        y: messageDelegate.is_start_of_day ? 0
            : messageDelegate.startsGroup ? messageDelegate.theme.groupGap : messageDelegate.theme.bubbleGap
        width: parent.width - x * 2
        spacing: Kirigami.Units.smallSpacing

        // The first message of a day
        Loader {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.largeSpacing * 2
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            active: messageDelegate.is_start_of_day
            visible: active
            sourceComponent: Caption {
                theme: messageDelegate.theme
                text: messageDelegate.section_date
                    + (messageDelegate.time.length > 0 ? " · " + messageDelegate.time : "")
            }
        }

        // Something the phone says about the conversation
        Loader {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: messageCol.width * 0.8
            active: messageDelegate.is_info
            visible: active
            sourceComponent: Caption {
                theme: messageDelegate.theme
                text: messageDelegate.body
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap

                FocusMark {
                    theme: messageDelegate.theme
                    visible: messageDelegate.current
                }
            }
        }

        // Who wrote it, in groups
        Loader {
            Layout.fillWidth: true
            Layout.leftMargin: messageDelegate.indent + messageDelegate.theme.bubblePadding
            active: messageDelegate.shows_sender && messageDelegate.sender_name.length > 0
            visible: active
            sourceComponent: Caption {
                theme: messageDelegate.theme
                text: messageDelegate.sender_name
                elide: Text.ElideRight
            }
        }

        // The bubble, with the picture of the sender on one side and the buttons on the other
        RowLayout {
            Layout.fillWidth: true
            layoutDirection: messageDelegate.from_me ? Qt.RightToLeft : Qt.LeftToRight
            spacing: Kirigami.Units.largeSpacing
            visible: !messageDelegate.is_info
            // The buttons fit in here also beside a single line, so none of them is cut or out of reach.
            Layout.minimumHeight: hoverSpot.neededHeight

            HoverHandler {
                id: rowHover
            }

            Loader {
                Layout.preferredWidth: messageDelegate.theme.smallAvatar
                Layout.preferredHeight: active ? messageDelegate.theme.smallAvatar : 0
                Layout.alignment: Qt.AlignBottom
                visible: !messageDelegate.from_me
                active: visible && messageDelegate.endsGroup
                sourceComponent: Badge {
                    name: messageDelegate.sender_name
                    picture: messageDelegate.avatar_url
                    colour: messageDelegate.sender_colour
                }
            }

            Rectangle {
                id: bubble

                // The buttons have their room even when they are not there, so nothing moves under the pointer.
                readonly property real maxWidth: Math.min(messageCol.width * 0.72, Kirigami.Units.gridUnit * 30,
                    messageCol.width - messageDelegate.indent - Kirigami.Units.largeSpacing * 2
                        - messageDelegate.theme.smallIconButton * 2)
                readonly property real round: messageDelegate.theme.bubbleRadius
                readonly property real tight: messageDelegate.theme.tightRadius
                readonly property bool textBelowMedia: bubbleText.visible || linkCard.active

                Layout.alignment: Qt.AlignBottom
                Layout.maximumWidth: maxWidth
                Layout.minimumWidth: round * 2
                // Text below a picture is as wide as the picture.
                implicitWidth: media.active ? Math.max(media.implicitWidth, textBelowMedia ? Kirigami.Units.gridUnit * 9 : 0)
                    : Math.min(content.implicitWidth, maxWidth)
                implicitHeight: content.implicitHeight
                color: media.active && !textBelowMedia && !quote.active ? "transparent" : messageDelegate.surface
                topLeftRadius: messageDelegate.from_me || messageDelegate.startsGroup ? round : tight
                bottomLeftRadius: messageDelegate.from_me || messageDelegate.endsGroup ? round : tight
                topRightRadius: !messageDelegate.from_me || messageDelegate.startsGroup ? round : tight
                bottomRightRadius: !messageDelegate.from_me || messageDelegate.endsGroup ? round : tight

                ColumnLayout {
                    id: content
                    width: parent.width
                    spacing: 0

                    Loader {
                        id: quote
                        Layout.fillWidth: true
                        Layout.margins: messageDelegate.theme.cardMargin
                        Layout.bottomMargin: media.active ? messageDelegate.theme.cardMargin : 0
                        active: messageDelegate.reply_to.length > 0
                        visible: active
                        sourceComponent: QuoteBlock {
                            theme: messageDelegate.theme
                            color: messageDelegate.theme.colors.inset(messageDelegate.surface)
                            ink: messageDelegate.ink
                            name: messageDelegate.reply_name
                            body: messageDelegate.reply_text
                            onClicked: messageDelegate.quoteClicked(messageDelegate.reply_to)
                        }
                    }

                    Loader {
                        id: media
                        Layout.fillWidth: true
                        active: messageDelegate.is_media
                        visible: active
                        sourceComponent: BubbleMedia {
                            theme: messageDelegate.theme
                            maxWidth: Math.min(messageCol.width * 0.6, Kirigami.Units.gridUnit * 20, bubble.maxWidth)
                            // Leaves room for more than the picture in a small window.
                            maxHeight: Math.min(messageDelegate.app.height / 2, Kirigami.Units.gridUnit * 18)
                            isVideo: messageDelegate.isVideo
                            url: messageDelegate.media_url
                            thumbnail: messageDelegate.thumbnail_url
                            mediaState: messageDelegate.media_state
                            pixelWidth: messageDelegate.media_width
                            pixelHeight: messageDelegate.media_height
                            sending: messageDelegate.status === "sending"
                            topLeftRadius: quote.active ? 0 : bubble.topLeftRadius
                            topRightRadius: quote.active ? 0 : bubble.topRightRadius
                            bottomLeftRadius: bubble.textBelowMedia ? 0 : bubble.bottomLeftRadius
                            bottomRightRadius: bubble.textBelowMedia ? 0 : bubble.bottomRightRadius
                            onOpened: {
                                messageDelegate.app.mediaViewer.show(messageDelegate.media_url, messageDelegate.mime_type)
                            }
                            onRequested: {
                                messageDelegate.app.messageListModel.open_media(messageDelegate.message_id)
                            }
                            onCancelled: messageDelegate.app.messageListModel.delete_message(messageDelegate.message_id)
                        }
                    }

                    // The text, with links to click
                    TextEdit {
                        id: bubbleText
                        Layout.fillWidth: true
                        Layout.leftMargin: messageDelegate.theme.bubblePadding
                        Layout.rightMargin: messageDelegate.theme.bubblePadding
                        Layout.topMargin: messageDelegate.theme.textPadding
                        Layout.bottomMargin: messageDelegate.theme.textPadding
                        text: messageDelegate.is_info ? "" : TextTools.linkify(messageDelegate.body,
                            messageDelegate.from_me || messageDelegate.isFailed ? color : messageDelegate.theme.colors.link)
                        textFormat: Text.RichText
                        color: messageDelegate.ink
                        wrapMode: Text.Wrap
                        readOnly: true
                        selectByMouse: true
                        // The keyboard goes from message to message.
                        activeFocusOnTab: false
                        selectionColor: messageDelegate.ink
                        selectedTextColor: messageDelegate.surface
                        font.family: Kirigami.Theme.defaultFont.family
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize
                        visible: messageDelegate.body.length > 0
                        onLinkActivated: function(link) {
                            if (TextTools.isWebAddress(link)) {
                                Qt.openUrlExternally(link)
                            }
                        }

                        // A HoverHandler would make the text take the right button, and the focus with it.
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: bubbleText.hoveredLink.length > 0 ? Qt.PointingHandCursor : Qt.IBeamCursor
                        }
                    }

                    Loader {
                        id: linkCard
                        Layout.fillWidth: true
                        Layout.margins: messageDelegate.theme.cardMargin
                        Layout.topMargin: 0
                        active: messageDelegate.link_url.length > 0 && messageDelegate.app.messageListModel.link_previews
                        visible: active
                        sourceComponent: LinkCard {
                            theme: messageDelegate.theme
                            color: messageDelegate.theme.colors.inset(messageDelegate.surface)
                            ink: messageDelegate.ink
                            title: messageDelegate.link_title
                            body: messageDelegate.link_text
                            host: messageDelegate.link_host
                            image: messageDelegate.link_image
                            onClicked: {
                                if (TextTools.isWebAddress(messageDelegate.link_url)) {
                                    Qt.openUrlExternally(messageDelegate.link_url)
                                }
                            }
                        }
                    }
                }

                Loader {
                    anchors.fill: parent
                    active: messageDelegate.current
                    sourceComponent: FocusMark {
                        theme: messageDelegate.theme
                    }
                }

                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: messageDelegate.app.messageMenu.openFor(messageDelegate)
                }

                // Outside the bubble and outside the layout, so nothing moves when it comes.
                Loader {
                    id: hoverSpot
                    readonly property real gap: Kirigami.Units.largeSpacing
                    readonly property real room: messageCol.width - messageDelegate.indent - bubble.width - gap
                    readonly property real buttonSize: messageDelegate.theme.smallIconButton
                    readonly property FontMetrics metrics: messageDelegate.theme.captionMetrics
                    // A wide bubble in a narrow window
                    readonly property bool stacked: messageDelegate.canAnswer
                        && room < buttonSize * 2 + Kirigami.Units.smallSpacing + Math.ceil(metrics.advanceWidth(messageDelegate.time))
                    // Many reactions reach further than a short bubble. The buttons end above them.
                    readonly property real below: footer.active && footer.width + gap > bubble.width ? messageDelegate.hang : 0
                    // Known before the pointer comes, so that nothing moves then
                    readonly property real neededHeight: !messageDelegate.canAnswer ? 0
                        : buttonSize + (stacked ? Math.ceil(metrics.height) : 0) + below

                    x: messageDelegate.from_me ? -width - gap : bubble.width + gap
                    y: Math.round(Math.min((bubble.height - height) / 2, bubble.height - below - height))
                    active: !messageDelegate.is_info && (rowHover.hovered || messageDelegate.current || holdsBar)
                    readonly property bool holdsBar: messageDelegate.app.reactionBar.visible
                        && messageDelegate.app.reactionBar.anchor === bubble
                    sourceComponent: HoverActions {
                        theme: messageDelegate.theme
                        time: messageDelegate.time + (messageDelegate.isSms ? " · SMS" : "")
                        fromMe: messageDelegate.from_me
                        // The keyboard has the menu for them.
                        hasButtons: messageDelegate.canAnswer && (rowHover.hovered || holdsBar)
                        stacked: hoverSpot.stacked && hasButtons
                        room: hoverSpot.room
                        onReact: button => messageDelegate.chooseReaction(button, Qt.rect(0, 0, button.width, button.height))
                        onReply: messageDelegate.reply()
                    }
                }
            }

            // Fill remaining space to push bubble to the correct side
            Item { Layout.fillWidth: true }
        }

        // On the lower edge of the bubble: the reactions, and the circle at the right of mine
        Loader {
            id: footer
            readonly property bool hasReactions: messageDelegate.reactions.length > 0
            readonly property bool hasMark: messageDelegate.shows_status && !messageDelegate.isFailed

            Layout.alignment: messageDelegate.from_me ? Qt.AlignRight : Qt.AlignLeft
            Layout.leftMargin: messageDelegate.indent + Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.topMargin: -messageCol.spacing - messageDelegate.hang
            active: !messageDelegate.is_info && (hasReactions || hasMark)
            visible: active
            z: 1
            sourceComponent: Row {
                spacing: Kirigami.Units.smallSpacing

                Loader {
                    id: reactionRow
                    active: footer.hasReactions
                    visible: active
                    sourceComponent: ReactionRow {
                        theme: messageDelegate.theme
                        reactions: messageDelegate.reactions
                        canReact: messageDelegate.canAnswer
                        maxWidth: bubble.maxWidth - Kirigami.Units.gridUnit * 2
                        onPicked: emoji => messageDelegate.app.react(messageDelegate.message_id, emoji)
                    }
                }
                Loader {
                    // In the middle of the first line of reactions
                    y: Math.round(((reactionRow.item?.lineHeight ?? height) - height) / 2)
                    active: footer.hasMark
                    visible: active
                    sourceComponent: StatusMark {
                        theme: messageDelegate.theme
                        delivery: messageDelegate.status
                    }
                }
            }
        }

        Loader {
            Layout.alignment: Qt.AlignRight
            Layout.rightMargin: messageDelegate.theme.bubblePadding
            active: messageDelegate.isFailed
            visible: active
            sourceComponent: FailedNote {
                theme: messageDelegate.theme
            }
        }
    }
}
