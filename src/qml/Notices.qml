import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Short notes at the bottom of the window, which go away by themselves or with a click.
T.Popup {
    id: notices

    required property Theme theme
    readonly property int limit: 3

    // `duration` is "short" or "long". The text can quote a server, so it stays plain.
    function show(text, duration) {
        list.append({ text: text, duration: duration === "short" ? 4000 : 12000 })
        if (list.count > limit) {
            list.remove(0)
        }
        // Again, to be above a dialog that opened since
        close()
        open()
    }

    parent: T.Overlay.overlay
    x: Math.round((parent.width - width) / 2)
    // Above the field for a new message
    y: parent.height - height - Kirigami.Units.gridUnit * 5
    implicitWidth: contentWidth
    implicitHeight: contentHeight
    closePolicy: T.Popup.NoAutoClose
    exit: null

    ListModel {
        id: list
        onCountChanged: if (count === 0) {
            notices.close()
        }
    }

    contentItem: Column {
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: list

            Rectangle {
                id: note
                required property int index
                required property string text
                required property int duration

                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(label.implicitWidth + label.x * 2, notices.parent.width - Kirigami.Units.gridUnit * 2,
                    Kirigami.Units.gridUnit * 28)
                height: label.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: notices.theme.popupRadius
                color: notices.theme.colors.tip
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text

                Text {
                    id: label
                    x: Kirigami.Units.largeSpacing * 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: note.width - x * 2
                    text: note.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: notices.theme.colors.tipInk
                }
                HoverHandler {
                    id: hover
                }
                TapHandler {
                    onTapped: list.remove(note.index)
                }
                Timer {
                    interval: note.duration
                    running: !hover.hovered
                    onTriggered: list.remove(note.index)
                }
            }
        }
    }
}
