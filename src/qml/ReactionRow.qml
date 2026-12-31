import QtQuick
import org.kde.kirigami as Kirigami

// The reactions to a message. The tooltip of each says whose it is.
Flow {
    id: row

    required property Theme theme
    // JSON from the model: [{ emoji, names, mine, is_picture }]
    required property string reactions
    required property real maxWidth
    property bool canReact: false
    readonly property real lineHeight: Math.ceil(metrics.height)

    signal picked(string emoji)

    width: {
        let all = 0
        for (let i = 0; i < repeater.count; i++) {
            all += (i > 0 ? spacing : 0) + (repeater.itemAt(i)?.width ?? 0)
        }
        return Math.min(all, maxWidth)
    }
    spacing: Kirigami.Units.smallSpacing

    FontMetrics {
        id: metrics
        font.family: row.theme.captionFont.family
        font.pointSize: row.theme.captionFont.pointSize * 1.5
    }

    Repeater {
        id: repeater
        model: JSON.parse(row.reactions)

        Item {
            id: reaction
            required property var modelData
            readonly property bool canTap: row.canReact && !modelData.is_picture

            width: Math.ceil(label.implicitWidth + (count.visible ? count.implicitWidth + 2 : 0))
            height: row.lineHeight

            Accessible.role: canTap ? Accessible.Button : Accessible.StaticText
            Accessible.name: modelData.emoji + " " + modelData.names.join(", ")
            Accessible.onPressAction: if (canTap) {
                row.picked(modelData.emoji)
            }

            Text {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: reaction.modelData.emoji
                textFormat: Text.PlainText
                font: metrics.font
                color: row.theme.colors.text
            }
            // Below the edge of the bubble, where its color is known
            Text {
                id: count
                anchors.left: label.right
                anchors.leftMargin: 2
                anchors.bottom: parent.bottom
                visible: reaction.modelData.names.length > 1
                text: reaction.modelData.names.length
                textFormat: Text.PlainText
                font: row.theme.captionFont
                color: row.theme.colors.text
            }

            HoverHandler {
                id: hover
                cursorShape: reaction.canTap ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
            TapHandler {
                enabled: reaction.canTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: row.picked(reaction.modelData.emoji)
            }

            Tip {
                theme: row.theme
                text: reaction.modelData.names.join(", ")
                shown: hover.hovered
            }
        }
    }
}
