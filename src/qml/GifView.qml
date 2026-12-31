import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Finds a GIF. `gifs` is the source: `GifSearch`, or a stand-in in the tests.
ColumnLayout {
    id: view

    required property var gifs
    required property Theme theme
    property bool editingKey: false
    readonly property bool needsKey: gifs.key_state === "missing"
    readonly property bool searchable: gifs.key_state === "saved" && !editingKey
    property string searched: ""

    signal back()
    signal chosen(string url)

    // Only after the user typed something. An empty field shows nothing.
    function find() {
        pause.stop()
        const text = search.text.trim()
        if (text === searched && gifs.problem.length === 0) {
            return
        }
        searched = text
        results.clear()
        if (text.length > 0) {
            gifs.search(text)
        } else {
            gifs.stop()
        }
    }

    spacing: Kirigami.Units.smallSpacing
    Component.onCompleted: gifs.open()
    Component.onDestruction: gifs.close()
    onSearchableChanged: if (searchable) {
        search.field.forceActiveFocus()
    }

    Connections {
        target: view.gifs
        function onFound(titles) {
            for (const title of JSON.parse(titles)) {
                results.append({ title: title, url: "", failed: false })
            }
        }
        function onPreview_ready(row, url) {
            results.set(row, { url: url, failed: url.length === 0 })
        }
        function onChosen(url) {
            view.chosen(url)
        }
    }

    ListModel {
        id: results
    }

    // One search for a word, not one for each letter
    Timer {
        id: pause
        interval: 600
        onTriggered: view.find()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        PillButton {
            theme: view.theme
            icon.name: "go-previous"
            text: "Back"
            onClicked: view.editingKey ? view.editingKey = false : view.back()
        }
        SearchPill {
            id: search
            theme: view.theme
            Layout.fillWidth: true
            visible: view.searchable
            // KLIPY asks for these words.
            hint: "Search KLIPY"
            onTextChanged: pause.restart()
            Keys.onReturnPressed: view.find()
            Keys.onEnterPressed: view.find()
            Keys.onDownPressed: grid.forceActiveFocus()
        }
        Text {
            Layout.fillWidth: true
            visible: !view.searchable
            text: "GIF search"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font: view.theme.titleFont
            color: view.theme.colors.text
        }
        PillButton {
            theme: view.theme
            visible: view.searchable
            icon.name: "configure"
            text: "KLIPY key"
            toolTip: "Change or remove the KLIPY key"
            onClicked: view.editingKey = true
        }
    }

    WarningNote {
        Layout.fillWidth: true
        theme: view.theme
        visible: view.gifs.problem.length > 0
        text: view.gifs.problem
        action: view.gifs.key_state === "unknown" ? "Try again" : ""
        onTriggered: view.gifs.open()
    }

    Loader {
        Layout.fillWidth: true
        active: view.needsKey || view.editingKey
        visible: active
        sourceComponent: GifKeyForm {
            gifs: view.gifs
            theme: view.theme
            onFinished: view.editingKey = false
        }
    }

    GridView {
        id: grid

        // For the scroll bar
        readonly property real barSpace: Kirigami.Units.largeSpacing
        readonly property int columns: Math.max(2, Math.floor((width - barSpace) / (Kirigami.Units.gridUnit * 6)))

        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.searchable
        model: results
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: Math.floor((width - barSpace) / columns)
        cellHeight: cellWidth
        // Each animation on screen keeps a frame or two in memory.
        cacheBuffer: 0
        keyNavigationEnabled: true
        activeFocusOnTab: count > 0
        onAtYEndChanged: loadMore()
        // One page may not fill a wide window.
        onCountChanged: Qt.callLater(loadMore)

        function loadMore() {
            forceLayout()
            if (atYEnd && count > 0) {
                view.gifs.load_more()
            }
        }
        Keys.onReturnPressed: view.gifs.choose(currentIndex)
        Keys.onEnterPressed: view.gifs.choose(currentIndex)
        Keys.onSpacePressed: view.gifs.choose(currentIndex)

        T.ScrollBar.vertical: ThinScrollBar {
            theme: view.theme
        }
        Kirigami.WheelHandler {
            target: grid
        }

        delegate: Item {
            id: cell
            required property int index
            required property string title
            required property string url
            required property bool failed

            width: grid.cellWidth
            height: grid.cellHeight

            Accessible.role: Accessible.Button
            Accessible.name: cell.title
            Accessible.onPressAction: view.gifs.choose(cell.index)

            Rectangle {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing / 2
                color: view.theme.colors.field
                clip: true

                // The backend lets only small GIF files through. One frame at a time.
                AnimatedImage {
                    id: picture
                    anchors.fill: parent
                    source: cell.url
                    cache: false
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    // An item stays visible when its window goes to the tray.
                    playing: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.medium
                    height: width
                    visible: cell.failed || picture.status !== Image.Ready
                    source: cell.failed ? "image-missing" : "image-x-generic"
                    color: view.theme.colors.subtleText
                    isMask: true
                }
            }
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.color: view.theme.colors.accent
                border.width: view.theme.focusWidth
                visible: mouse.containsMouse || (grid.activeFocus && grid.currentIndex === cell.index)
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    grid.currentIndex = cell.index
                    view.gifs.choose(cell.index)
                }
            }
        }

        EmptyNote {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            theme: view.theme
            visible: grid.count === 0 && !view.gifs.busy && view.gifs.problem.length === 0
            text: view.searched.length > 0 ? "No GIFs found" : "Type what you are looking for"
        }
        Loader {
            anchors.centerIn: parent
            active: view.gifs.busy
            sourceComponent: Spinner {
                theme: view.theme
            }
        }
    }

    Item {
        Layout.fillHeight: true
        visible: !view.searchable
    }

    Text {
        Layout.alignment: Qt.AlignRight
        text: "Powered by KLIPY"
        textFormat: Text.PlainText
        font: view.theme.captionFont
        color: view.theme.colors.subtleText
    }
}
