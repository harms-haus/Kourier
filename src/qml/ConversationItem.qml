import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// One row of the conversation list.
T.ItemDelegate {
    id: row

    required property int index
    required property string name
    required property string preview
    required property string time
    required property string avatar_url
    required property string colour
    required property bool is_group_chat
    required property bool unread
    required property bool muted
    required property string conversation_id

    required property Theme theme
    // The arrow keys are here.
    property bool current: false
    // For the header of the open conversation
    readonly property var person: ({ picture: avatar_url, colour: colour, isGroup: is_group_chat })
    readonly property bool standsOut: unread && !muted
    readonly property color ink: highlighted ? theme.colors.selectedInk : theme.colors.text
    readonly property color subtleInk: highlighted || standsOut ? ink : theme.colors.subtleText

    text: name
    implicitHeight: implicitContentHeight + topPadding + bottomPadding
    padding: Kirigami.Units.mediumSpacing + Kirigami.Units.smallSpacing / 2
    leftInset: Kirigami.Units.largeSpacing
    rightInset: Kirigami.Units.largeSpacing
    leftPadding: leftInset + padding
    rightPadding: rightInset + Kirigami.Units.largeSpacing * 2
    hoverEnabled: true

    background: Rectangle {
        radius: height / 2
        readonly property color base: row.highlighted ? row.theme.colors.selected : row.theme.colors.panel
        color: row.down ? Qt.tint(base, row.theme.colors.pressed(row.ink))
            : row.hovered ? Qt.tint(base, row.theme.colors.hover(row.ink)) : base
        border.width: row.current ? row.theme.focusWidth : 0
        border.color: row.highlighted ? row.ink : row.theme.colors.accent
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        Badge {
            Layout.preferredWidth: row.theme.avatar
            Layout.preferredHeight: row.theme.avatar
            name: row.name
            picture: row.avatar_url
            colour: row.colour
            isGroup: row.is_group_chat
        }

        ColumnLayout {
            spacing: Math.round(Kirigami.Units.smallSpacing / 2)
            Layout.fillWidth: true

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Text {
                    Layout.fillWidth: true
                    text: row.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.ink
                    font.family: Kirigami.Theme.defaultFont.family
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize
                    font.weight: row.standsOut ? Font.Bold : Font.Normal
                }
                Loader {
                    objectName: "mutedMark"
                    active: row.muted
                    visible: active
                    sourceComponent: MutedMark {
                        ink: row.subtleInk
                    }
                }
                Text {
                    text: row.time
                    textFormat: Text.PlainText
                    font: row.theme.captionFont
                    color: row.subtleInk
                    visible: row.time.length > 0
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Text {
                    Layout.fillWidth: true
                    text: row.preview
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font: row.theme.captionFont
                    color: row.subtleInk
                }
                Rectangle {
                    objectName: "unreadDot"
                    Layout.preferredWidth: Kirigami.Units.smallSpacing * 2
                    Layout.preferredHeight: Kirigami.Units.smallSpacing * 2
                    radius: width / 2
                    color: row.highlighted ? row.ink : row.theme.colors.accent
                    visible: row.standsOut
                }
            }
        }
    }
}
