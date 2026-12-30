import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// The reactions that Google Messages offers.
Controls.Popup {
    id: picker

    signal picked(string emoji)

    padding: Kirigami.Units.smallSpacing

    contentItem: Row {
        Repeater {
            model: ["👍", "❤️", "😂", "😮", "😢", "😠", "👎"]

            Controls.ToolButton {
                required property string modelData

                text: modelData
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.4
                Accessible.name: "React with " + modelData
                onClicked: {
                    picker.close()
                    picker.picked(modelData)
                }
            }
        }
    }
}
