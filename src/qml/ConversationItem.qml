import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.delegates as Delegates

// One row of the conversation list.
Delegates.RoundedItemDelegate {
    id: conversationDelegate

    required property int index
    required property string name
    required property string preview
    required property string time
    required property string avatar_url
    required property string colour
    required property bool is_group_chat
    required property bool unread
    required property string conversation_id

    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing

        Badge {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5
            Layout.preferredHeight: Kirigami.Units.gridUnit * 2.5
            name: conversationDelegate.name
            picture: conversationDelegate.avatar_url
            colour: conversationDelegate.colour
            isGroup: conversationDelegate.is_group_chat
        }

        // Name + preview + timestamp
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Controls.Label {
                    text: conversationDelegate.name
                    elide: Text.ElideRight
                    font.weight: conversationDelegate.unread ? Font.Bold : Font.Normal
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                }

                Controls.Label {
                    text: conversationDelegate.time
                    font: Kirigami.Theme.smallFont
                    color: conversationDelegate.unread
                        ? Kirigami.Theme.highlightColor
                        : Kirigami.Theme.disabledTextColor
                    textFormat: Text.PlainText
                    visible: conversationDelegate.time.length > 0
                }
            }

            Controls.Label {
                text: conversationDelegate.preview
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
                color: Kirigami.Theme.disabledTextColor
                textFormat: Text.PlainText
                Layout.fillWidth: true
            }
        }

        // Unread indicator dot
        Rectangle {
            Layout.preferredWidth: Kirigami.Units.smallSpacing * 2
            Layout.preferredHeight: Kirigami.Units.smallSpacing * 2
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2
            color: Kirigami.Theme.highlightColor
            visible: conversationDelegate.unread
        }
    }
}
