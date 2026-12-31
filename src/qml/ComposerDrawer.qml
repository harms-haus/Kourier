import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// What the "+" of the composer opens: a choice of things to add, or the GIF search.
Item {
    id: drawer

    required property var gifs
    // Room for the GIF search
    required property real maxHeight
    // "", "choices" or "gifs"
    property string page: ""

    // The user is done with it.
    signal dismissed()
    signal fileRequested()
    signal gifChosen(string url)

    function open() {
        page = "choices"
    }

    function close() {
        page = ""
    }

    readonly property real wantedHeight: page === "gifs" ? Math.min(maxHeight, Kirigami.Units.gridUnit * 22)
        : page === "choices" ? choices.implicitHeight : 0

    implicitHeight: wantedHeight
    visible: height > 0
    clip: true

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Kirigami.Units.shortDuration
            easing.type: Easing.OutCubic
        }
    }

    onPageChanged: if (page === "choices") {
        file.forceActiveFocus()
    }
    Keys.onEscapePressed: dismissed()

    RowLayout {
        id: choices
        width: parent.width
        visible: drawer.page === "choices"
        spacing: Kirigami.Units.smallSpacing

        Controls.Button {
            id: file
            icon.name: "document-open"
            text: "File"
            onClicked: {
                drawer.close()
                drawer.fileRequested()
            }
            Keys.onRightPressed: gif.forceActiveFocus()
        }
        Controls.Button {
            id: gif
            icon.name: "image-gif"
            text: "GIF"
            onClicked: drawer.page = "gifs"
            Keys.onLeftPressed: file.forceActiveFocus()
        }
        Item {
            Layout.fillWidth: true
        }
    }

    Loader {
        anchors.fill: parent
        active: drawer.page === "gifs"
        sourceComponent: GifView {
            gifs: drawer.gifs
            onBack: drawer.open()
            onChosen: url => {
                drawer.close()
                drawer.gifChosen(url)
            }
        }
    }
}
