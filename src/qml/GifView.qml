import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// Finds a GIF. `gifs` is the source: `GifSearch`, or a stand-in in the tests.
ColumnLayout {
    id: view

    required property var gifs
    property bool editingKey: false
    readonly property bool needsKey: gifs.key_state === "missing"
    readonly property bool searchable: gifs.key_state === "saved" && !editingKey
    property string searched: ""

    signal back()
    signal chosen(string url)

    // Only after the user typed something. An empty field shows nothing.
    function search() {
        pause.stop()
        const text = field.text.trim()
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
        field.forceActiveFocus()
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
        onTriggered: view.search()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Controls.ToolButton {
            icon.name: "go-previous"
            text: "Back"
            display: Controls.AbstractButton.IconOnly
            onClicked: view.editingKey ? view.editingKey = false : view.back()
        }
        Kirigami.SearchField {
            id: field
            Layout.fillWidth: true
            visible: view.searchable
            // KLIPY asks for these words.
            placeholderText: "Search KLIPY"
            focusSequence: ""
            onTextChanged: pause.restart()
            Keys.onReturnPressed: view.search()
            Keys.onEnterPressed: view.search()
            Keys.onDownPressed: grid.forceActiveFocus()
        }
        Kirigami.Heading {
            Layout.fillWidth: true
            visible: !view.searchable
            level: 3
            text: "GIF search"
        }
        Controls.ToolButton {
            visible: view.searchable
            icon.name: "configure"
            text: "KLIPY key"
            display: Controls.AbstractButton.IconOnly
            onClicked: view.editingKey = true
            Controls.ToolTip.text: "Change or remove the KLIPY key"
            Controls.ToolTip.visible: hovered
            Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: view.gifs.problem.length > 0
        type: Kirigami.MessageType.Warning
        // It shows rich text, and the keyring can add its own words.
        text: view.gifs.problem.replace(/</g, "\u2039")
        actions: Kirigami.Action {
            text: "Try again"
            icon.name: "view-refresh"
            visible: view.gifs.key_state === "unknown"
            onTriggered: view.gifs.open()
        }
    }

    Loader {
        Layout.fillWidth: true
        active: view.needsKey || view.editingKey
        visible: active
        sourceComponent: GifKeyForm {
            gifs: view.gifs
            onFinished: view.editingKey = false
        }
    }

    Controls.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.searchable

        GridView {
            id: grid

            readonly property int columns: Math.max(2, Math.floor(width / (Kirigami.Units.gridUnit * 6)))

            model: results
            clip: true
            cellWidth: Math.floor(width / columns)
            cellHeight: cellWidth
            // Each animation on screen keeps a frame or two in memory.
            cacheBuffer: 0
            keyNavigationEnabled: true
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
                    color: Kirigami.Theme.alternateBackgroundColor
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
                        opacity: 0.5
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: Kirigami.Theme.highlightColor
                    border.width: 2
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

            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 4
                visible: grid.count === 0 && !view.gifs.busy && view.gifs.problem.length === 0
                text: view.searched.length > 0 ? "No GIFs found" : "Type what you are looking for"
            }
            Controls.BusyIndicator {
                anchors.centerIn: parent
                visible: running
                running: view.gifs.busy
            }
        }
    }

    Item {
        Layout.fillHeight: true
        visible: !view.searchable
    }

    Controls.Label {
        Layout.alignment: Qt.AlignRight
        text: "Powered by KLIPY"
        font: Kirigami.Theme.smallFont
        opacity: 0.7
    }
}
