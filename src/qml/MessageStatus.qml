import QtQuick
import org.kde.kirigami as Kirigami

// When a message was sent and how far it got.
Row {
    id: line

    required property Theme theme
    required property string time
    // As the model has it. Empty for a message from someone else.
    required property string delivery
    required property bool isSms

    readonly property bool failed: delivery === "failed"
    readonly property var deliveries: ({ sending: "Sending", sent: "Sent", received: "Delivered", read: "Read",
        failed: "Failed to send" })

    spacing: Kirigami.Units.smallSpacing

    Loader {
        anchors.verticalCenter: parent.verticalCenter
        active: line.failed
        visible: active
        sourceComponent: AlertMark {
            ink: line.theme.colors.error
            surface: line.theme.colors.panel
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        // What went wrong comes first.
        text: (line.failed ? [line.deliveries.failed, line.time] : [line.time, line.deliveries[line.delivery] || ""])
            .concat(line.isSms ? "SMS" : "").filter(part => part.length > 0).join(" · ")
        textFormat: Text.PlainText
        font.family: line.theme.captionFont.family
        font.pointSize: line.theme.captionFont.pointSize
        font.weight: line.failed ? Font.DemiBold : Font.Normal
        color: line.failed ? line.theme.colors.error : line.theme.colors.subtleText
    }
}
