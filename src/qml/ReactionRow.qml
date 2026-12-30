import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// The reactions under a message.
Row {
    id: row

    // JSON from the model: [{ emoji, names, mine, is_picture }]
    property string reactions
    property bool canReact: false

    signal picked(string emoji)

    spacing: Kirigami.Units.smallSpacing
    visible: reactions.length > 0

    Repeater {
        model: row.reactions.length > 0 ? JSON.parse(row.reactions) : []

        Rectangle {
            id: pill
            required property var modelData
            readonly property bool canTap: row.canReact && !modelData.is_picture

            width: label.implicitWidth + Kirigami.Units.largeSpacing * 2
            height: label.implicitHeight + Kirigami.Units.smallSpacing
            radius: height / 2
            color: modelData.mine
                ? Kirigami.ColorUtils.tintWithAlpha(Kirigami.Theme.backgroundColor, Kirigami.Theme.highlightColor, 0.3)
                : Kirigami.Theme.backgroundColor
            border.width: 1
            border.color: modelData.mine
                ? Kirigami.Theme.highlightColor
                : Qt.alpha(Kirigami.Theme.textColor, 0.2)

            Controls.Label {
                id: label
                anchors.centerIn: parent
                text: pill.modelData.emoji + (pill.modelData.names.length > 1 ? " " + pill.modelData.names.length : "")
                textFormat: Text.PlainText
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

            // Tooltips can show rich text, and names are not ours.
            Controls.ToolTip.text: pill.modelData.names.join(", ").replace(/</g, "\u2039")
            Controls.ToolTip.visible: hover.hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
