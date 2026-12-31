import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// The tooltip of the item it is in. It exists only while it shows, because most never do.
Loader {
    id: tip

    required property Theme theme
    // Shown as plain text, so names from others are safe here.
    required property string text
    // Whether the pointer is on the item
    required property bool shown

    anchors.fill: parent
    active: shown && text.length > 0
    sourceComponent: T.ToolTip {
        id: bubble
        parent: tip
        text: tip.text
        delay: Kirigami.Units.toolTipDelay
        x: Math.round((tip.width - width) / 2)
        y: -height - Kirigami.Units.smallSpacing
        margins: Kirigami.Units.smallSpacing
        horizontalPadding: Kirigami.Units.largeSpacing
        verticalPadding: Kirigami.Units.smallSpacing
        implicitWidth: Math.min(label.implicitWidth + leftPadding + rightPadding, Kirigami.Units.gridUnit * 16)
        implicitHeight: label.implicitHeight + topPadding + bottomPadding
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent
        Component.onCompleted: open()

        contentItem: Text {
            id: label
            text: bubble.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font: tip.theme.captionFont
            color: tip.theme.colors.tipInk
        }
        background: Rectangle {
            radius: tip.theme.tipRadius
            color: tip.theme.colors.tip
        }
    }
}
