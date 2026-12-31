import QtQuick
import org.kde.kirigami as Kirigami

// The reactions under a message.
Row {
    id: row

    required property Theme theme
    // JSON from the model: [{ emoji, names, mine, is_picture }]
    required property string reactions
    property bool canReact: false

    signal picked(string emoji)

    Repeater {
        model: JSON.parse(row.reactions)

        Rectangle {
            id: pill
            required property var modelData
            readonly property bool canTap: row.canReact && !modelData.is_picture

            width: label.implicitWidth + Kirigami.Units.largeSpacing * 2
            height: label.implicitHeight + Kirigami.Units.mediumSpacing
            radius: height / 2
            color: modelData.mine ? row.theme.colors.selected : row.theme.colors.field
            // Sets it apart from the bubble it hangs on.
            border.width: 2
            border.color: row.theme.colors.panel

            Text {
                id: label
                anchors.centerIn: parent
                text: pill.modelData.emoji + (pill.modelData.names.length > 1 ? " " + pill.modelData.names.length : "")
                textFormat: Text.PlainText
                font: row.theme.captionFont
                color: pill.modelData.mine ? row.theme.colors.selectedInk : row.theme.colors.text
            }

            HoverHandler {
                id: hover
                cursorShape: pill.canTap ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            TapHandler {
                enabled: pill.canTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: row.picked(pill.modelData.emoji)
            }

            Tip {
                theme: row.theme
                text: pill.modelData.names.join(", ")
                shown: hover.hovered
            }
        }
    }
}
