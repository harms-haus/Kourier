import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import "text.js" as TextTools

Item {
    id: messageDelegate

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

    signal quoteClicked(string id)

    // Asked for only once the message is near the screen.
    Component.onCompleted: root.messageListModel.request_link_preview(message_id)
    onBodyChanged: root.messageListModel.request_link_preview(message_id)

    Connections {
        target: root.messageListModel
        function onLink_previewsChanged() {
            root.messageListModel.request_link_preview(messageDelegate.message_id)
        }
    }

    // SMS has neither reactions nor replies, and a local message has no id to refer to.
    readonly property bool canAnswer: transport_type === 4 && !is_local && !is_info

    function react(emoji) {
        root.react(messageDelegate.message_id, emoji)
    }

    function reply() {
        const text = messageDelegate.body.length > 0 ? messageDelegate.body
            : messageDelegate.isVideo ? "Video" : "Picture"
        root.replyTo(messageDelegate.message_id, messageDelegate.sender_name, text)
    }

    function chooseReaction(item, spot) {
        root.reactionBar.showFor(messageDelegate.message_id, bubble, messageDelegate.from_me, item, spot)
    }

    // Leaves room for the scroll bar.
    width: ListView.view ? ListView.view.width - Kirigami.Units.gridUnit : 0
    height: messageCol.implicitHeight

    readonly property bool isFailed: messageDelegate.status === "failed"
    readonly property bool isSending: messageDelegate.status === "sending"
    // 1=SMS, 2=Downloaded MMS, 3=Undownloaded MMS
    readonly property bool isSms: messageDelegate.transport_type === 1 || messageDelegate.transport_type === 2 || messageDelegate.transport_type === 3
    readonly property bool isVideo: messageDelegate.mime_type.startsWith("video/")

    ColumnLayout {
        id: messageCol
        width: parent.width
        spacing: Kirigami.Units.smallSpacing

        TextInput {
            id: clipboardHelper
            visible: true
            width: 0
            height: 0
            opacity: 0
        }

        // Date header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: sectionLabel.implicitHeight + Kirigami.Units.largeSpacing * 2
            visible: messageDelegate.is_start_of_day

            Controls.Label {
                id: sectionLabel
                anchors.centerIn: parent
                text: messageDelegate.section_date
                font: Kirigami.Theme.smallFont
                color: Kirigami.Theme.disabledTextColor

                background: Rectangle {
                    color: Kirigami.Theme.backgroundColor
                    radius: height / 2
                    x: -Kirigami.Units.largeSpacing
                    y: -Math.round(Kirigami.Units.smallSpacing / 2)
                    width: sectionLabel.implicitWidth + Kirigami.Units.largeSpacing * 2
                    height: sectionLabel.implicitHeight + Kirigami.Units.smallSpacing
                }
            }
        }

        // info message
        Controls.Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            visible: messageDelegate.is_info
            text: messageDelegate.body
            textFormat: Text.PlainText
            color: Kirigami.Theme.disabledTextColor
            font.family: Kirigami.Theme.smallFont.family
            font.pointSize: Kirigami.Theme.smallFont.pointSize + 1
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            Layout.maximumWidth: parent.width * 0.8
        }

        // Who wrote it, in groups
        Controls.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit * 1.75 + Kirigami.Units.smallSpacing * 2
            text: messageDelegate.sender_name
            textFormat: Text.PlainText
            color: Kirigami.Theme.disabledTextColor
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            visible: messageDelegate.shows_sender && text.length > 0
        }

        // Bubble row with avatar
        RowLayout {
            Layout.fillWidth: true
            layoutDirection: messageDelegate.from_me ? Qt.RightToLeft : Qt.LeftToRight
            spacing: Kirigami.Units.smallSpacing
            visible: !messageDelegate.is_info

            HoverHandler {
                id: rowHover
            }

            Badge {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 1.75
                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.75
                Layout.alignment: Qt.AlignBottom
                visible: !messageDelegate.from_me
                name: messageDelegate.sender_name
                picture: messageDelegate.avatar_url
                colour: messageDelegate.sender_colour
            }

            Rectangle {
                id: bubble

                Layout.maximumWidth: messageCol.width * 0.75
                Layout.minimumWidth: Kirigami.Units.gridUnit * 3
                implicitWidth: Math.min(
                    bubbleContent.implicitWidth + Kirigami.Units.gridUnit * 1.5,
                    messageCol.width * 0.75
                )
                implicitHeight: bubbleContent.implicitHeight + Kirigami.Units.gridUnit * 1
                radius: Kirigami.Units.gridUnit * 0.5
                
                // Diff color for SMS vs RCS if sent by us
                color: messageDelegate.isFailed
                    ? Qt.rgba(Kirigami.Theme.negativeTextColor.r,
                              Kirigami.Theme.negativeTextColor.g,
                              Kirigami.Theme.negativeTextColor.b, 0.15)
                    : messageDelegate.from_me
                        ? (messageDelegate.isSms ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.highlightColor)
                        : Kirigami.Theme.alternateBackgroundColor
                border.width: messageDelegate.isFailed ? 1
                    : messageDelegate.from_me ? 0 : 1
                border.color: messageDelegate.isFailed
                    ? Kirigami.Theme.negativeTextColor
                    : messageDelegate.from_me
                        ? "transparent"
                        : Qt.rgba(
                            Kirigami.Theme.textColor.r,
                            Kirigami.Theme.textColor.g,
                            Kirigami.Theme.textColor.b,
                            0.15)

                ColumnLayout {
                    id: bubbleContent
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.gridUnit * 0.5
                    spacing: Kirigami.Units.smallSpacing

                    QuoteBlock {
                        Layout.fillWidth: true
                        visible: messageDelegate.reply_to.length > 0
                        name: messageDelegate.reply_name
                        body: messageDelegate.reply_text
                        textColor: bubbleText.color
                        onClicked: messageDelegate.quoteClicked(messageDelegate.reply_to)
                    }

                    // ── Image media ──
                    SafeImage {
                        id: mediaImage
                        // Calculate stable height from server-provided dimensions
                        readonly property real maxW: messageCol.width * 0.6
                        readonly property real maxH: Kirigami.Units.gridUnit * 15
                        readonly property bool hasDimensions: messageDelegate.media_width > 0 && messageDelegate.media_height > 0
                        readonly property real scaledHeight: hasDimensions
                            ? Math.min(maxH, (messageDelegate.media_height / messageDelegate.media_width) * Math.min(maxW, messageDelegate.media_width))
                            : -1

                        Layout.maximumWidth: maxW
                        Layout.maximumHeight: maxH
                        Layout.preferredHeight: hasDimensions ? scaledHeight : -1
                        Layout.preferredWidth: hasDimensions
                            ? Math.min(maxW, messageDelegate.media_width * (scaledHeight / messageDelegate.media_height))
                            : -1
                        Layout.alignment: Qt.AlignHCenter
                        Layout.margins: 0
                        source: messageDelegate.isVideo ? "" : messageDelegate.media_url
                        visible: messageDelegate.is_media && messageDelegate.media_url.length > 0 && !messageDelegate.isVideo

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mediaViewerDialog.show(messageDelegate.media_url, messageDelegate.mime_type)
                        }

                        Controls.ProgressBar {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: Kirigami.Units.smallSpacing
                            indeterminate: true
                            visible: messageDelegate.isSending
                        }

                        // Cancel upload button
                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: Kirigami.Units.smallSpacing
                            width: Kirigami.Units.gridUnit * 1.5
                            height: Kirigami.Units.gridUnit * 1.5
                            radius: width / 2
                            color: Qt.rgba(0.8, 0.1, 0.1, 0.85)
                            visible: messageDelegate.isSending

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
                                onClicked: messageListModel.delete_message(messageDelegate.message_id)
                            }
                        }
                    }

                    // ── Video media (thumbnail with play overlay) ──
                    Item {
                        Layout.maximumWidth: messageCol.width * 0.6
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 9
                        Layout.alignment: Qt.AlignHCenter
                        visible: messageDelegate.is_media && messageDelegate.isVideo

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.3)
                            radius: Kirigami.Units.smallSpacing
                            clip: true

                            SafeImage {
                                anchors.fill: parent
                                source: messageDelegate.thumbnail_url
                                crop: true
                                visible: messageDelegate.thumbnail_url.length > 0
                            }

                            // Dark overlay to make the play button and text readable
                            Rectangle {
                                anchors.fill: parent
                                color: Qt.rgba(0, 0, 0, 0.3)
                            }

                            // Play button overlay
                            Rectangle {
                                anchors.centerIn: parent
                                width: Kirigami.Units.gridUnit * 3
                                height: Kirigami.Units.gridUnit * 3
                                radius: width / 2
                                color: Qt.rgba(0, 0, 0, 0.6)

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: Kirigami.Units.iconSizes.medium
                                    height: Kirigami.Units.iconSizes.medium
                                    source: "media-playback-start"
                                    color: "white"
                                    visible: messageDelegate.media_state !== "loading"
                                }

                                Controls.BusyIndicator {
                                    anchors.fill: parent
                                    running: visible
                                    visible: messageDelegate.media_state === "loading"
                                }
                            }

                            // "Video" label
                            Controls.Label {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.margins: Kirigami.Units.smallSpacing
                                text: messageDelegate.media_state === "failed" ? "Video failed. Click to retry." : "Video"
                                color: "white"
                                font: Kirigami.Theme.smallFont
                            }

                            Controls.ProgressBar {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: Kirigami.Units.smallSpacing
                                indeterminate: true
                                visible: messageDelegate.isSending
                            }

                            // Cancel upload button
                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Kirigami.Units.smallSpacing
                                width: Kirigami.Units.gridUnit * 1.5
                                height: Kirigami.Units.gridUnit * 1.5
                                radius: width / 2
                                color: Qt.rgba(0.8, 0.1, 0.1, 0.85)
                                visible: messageDelegate.isSending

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
                                    onClicked: messageListModel.delete_message(messageDelegate.message_id)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            // Leaves the cancel button reachable during an upload.
                            enabled: !messageDelegate.isSending
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (messageDelegate.media_url.length > 0) {
                                    mediaViewerDialog.show(messageDelegate.media_url, messageDelegate.mime_type)
                                } else {
                                    messageListModel.open_media(messageDelegate.message_id)
                                }
                            }
                        }
                    }

                    Controls.BusyIndicator {
                        Layout.alignment: Qt.AlignHCenter
                        visible: messageDelegate.is_media && !messageDelegate.isVideo
                            && messageDelegate.media_state === "loading"
                    }

                    Controls.Button {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Load picture"
                        icon.name: "view-refresh"
                        visible: messageDelegate.is_media && !messageDelegate.isVideo
                            && messageDelegate.media_state === "failed"
                        onClicked: messageListModel.open_media(messageDelegate.message_id)
                    }

                    // ── Message body text with clickable links ──
                    TextEdit {
                        id: bubbleText
                        Layout.fillWidth: true
                        text: TextTools.linkify(messageDelegate.body, messageDelegate.from_me ? color : Kirigami.Theme.linkColor)
                        textFormat: Text.RichText
                        color: messageDelegate.isFailed
                            ? Kirigami.Theme.negativeTextColor
                            : messageDelegate.from_me
                                ? (messageDelegate.isSms ? Kirigami.Theme.backgroundColor : Kirigami.Theme.highlightedTextColor)
                                : Kirigami.Theme.textColor
                        wrapMode: Text.WordWrap
                        readOnly: true
                        selectByMouse: true
                        selectedTextColor: messageDelegate.from_me
                            ? Kirigami.Theme.textColor
                            : Kirigami.Theme.highlightedTextColor
                        selectionColor: messageDelegate.from_me
                            ? Kirigami.Theme.backgroundColor
                            : Kirigami.Theme.highlightColor
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize
                        visible: messageDelegate.body.length > 0
                        onLinkActivated: function(link) {
                            if (TextTools.isWebAddress(link)) {
                                Qt.openUrlExternally(link)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: parent.hoveredLink.length > 0 ? Qt.PointingHandCursor : Qt.IBeamCursor
                        }
                    }

                    LinkCard {
                        Layout.fillWidth: true
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                        visible: root.messageListModel.link_previews && messageDelegate.link_url.length > 0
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

                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    onTapped: root.statusVisibleIndex = messageDelegate.index
                }

                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: messageContextMenu.popup()
                }

                Controls.Menu {
                    id: messageContextMenu

                    Controls.MenuItem {
                        text: "Reply"
                        icon.name: "mail-reply-sender"
                        enabled: messageDelegate.canAnswer
                        onTriggered: messageDelegate.reply()
                    }

                    Controls.MenuItem {
                        id: reactEntry
                        text: "React…"
                        icon.name: "smiley"
                        enabled: messageDelegate.canAnswer
                        onTriggered: {
                            // Beside the pointer, with room for a hand that is not quite steady
                            const near = Application.styleHints.startDragDistance
                            messageDelegate.chooseReaction(reactEntry,
                                Qt.rect(reactEntry.pressX - near, reactEntry.pressY - near, near * 2, near * 2))
                        }
                    }

                    Controls.MenuItem {
                        text: "Copy text"
                        icon.name: "edit-copy"
                        enabled: messageDelegate.body.length > 0
                        onTriggered: {
                            clipboardHelper.text = messageDelegate.body;
                            clipboardHelper.selectAll();
                            clipboardHelper.copy();
                        }
                    }

                    Controls.MenuItem {
                        text: "Delete message"
                        icon.name: "edit-delete"
                        enabled: (messageDelegate.from_me || messageDelegate.is_local) && !messageDelegate.is_info
                        onTriggered: {
                            root.messageListModel.delete_message(messageDelegate.message_id)
                        }
                    }
                }
            }

            // Shown while the pointer is on the message
            Row {
                Layout.alignment: Qt.AlignVCenter
                opacity: rowHover.hovered || (root.reactionBar.visible && root.reactionBar.anchor === bubble) ? 1 : 0
                visible: messageDelegate.canAnswer

                Controls.ToolButton {
                    id: reactButton
                    icon.name: "smiley"
                    text: "React"
                    display: Controls.AbstractButton.IconOnly
                    onClicked: messageDelegate.chooseReaction(reactButton, Qt.rect(0, 0, width, height))
                }
                Controls.ToolButton {
                    icon.name: "mail-reply-sender"
                    text: "Reply"
                    display: Controls.AbstractButton.IconOnly
                    onClicked: messageDelegate.reply()
                }
            }

            // Fill remaining space to push bubble to the correct side
            Item { Layout.fillWidth: true }
        }

        ReactionRow {
            Layout.alignment: messageDelegate.from_me ? Qt.AlignRight : Qt.AlignLeft
            Layout.leftMargin: messageDelegate.from_me ? 0 : Kirigami.Units.gridUnit * 2.5
            Layout.rightMargin: Kirigami.Units.largeSpacing
            // Hangs on the bubble
            Layout.topMargin: -Kirigami.Units.largeSpacing
            reactions: messageDelegate.reactions
            canReact: messageDelegate.canAnswer
            onPicked: emoji => messageDelegate.react(emoji)
            z: 1
        }

        // Status row (time + delivery icon)
        RowLayout {
            Layout.alignment: messageDelegate.from_me ? Qt.AlignRight : Qt.AlignLeft
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.leftMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            visible: !messageDelegate.is_info && messageDelegate.index === root.statusVisibleIndex

            Controls.Label {
                text: messageDelegate.time
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
            }
            Controls.Label {
                text: "\u00B7"
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
                visible: messageDelegate.from_me
            }
            // Failed status: show error text instead of icon
            Controls.Label {
                text: "Failed to send"
                color: Kirigami.Theme.negativeTextColor
                font: Kirigami.Theme.smallFont
                visible: messageDelegate.isFailed
            }
            // Normal status icon
            Image {
                width: 18
                height: 12
                fillMode: Image.PreserveAspectFit
                visible: messageDelegate.from_me && !messageDelegate.isFailed
                source: messageDelegate.status === "read"
                    ? "qrc:/svg/readIcon.svg"
                    : messageDelegate.status === "received"
                        ? "qrc:/svg/receivedIcon.svg"
                        : messageDelegate.status === "sending"
                            ? "qrc:/svg/sendingIcon.svg"
                            : "qrc:/svg/sentIcon.svg"
            }
        }
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onTapped: root.statusVisibleIndex = messageDelegate.index
    }
}
