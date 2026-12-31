import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Shows one picture or video in the whole window.
T.Popup {
    id: viewer

    // The main window
    required property var app
    readonly property Theme theme: app.theme

    property string sourceUrl: ""
    property string mimeType: ""
    readonly property bool isVideo: mimeType.startsWith("video/")
    // At its own size, and larger than the window
    property bool zoomed: false

    function show(url, type) {
        mimeType = type
        sourceUrl = url
        zoomed = false
        open()
    }

    function save() {
        const path = app.messageListModel.save_media(sourceUrl)
        if (path.length > 0) {
            app.notify("Saved to " + path, "long")
        } else {
            app.notify("Failed to save media", "short")
        }
    }

    parent: T.Overlay.overlay
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    modal: true
    dim: false
    focus: true
    onClosed: sourceUrl = ""

    background: Rectangle {
        color: viewer.theme.colors.backdrop
    }
    contentItem: Item {
        clip: true

        Loader {
            anchors.fill: parent
            active: viewer.visible && viewer.sourceUrl.length > 0
            sourceComponent: viewer.isVideo ? video : picture
        }

        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            PillButton {
                theme: viewer.theme
                fill: viewer.theme.colors.scrim
                ink: viewer.theme.colors.scrimInk
                icon.name: "download"
                text: "Save to Downloads"
                onClicked: viewer.save()
            }
            PillButton {
                theme: viewer.theme
                fill: viewer.theme.colors.scrim
                ink: viewer.theme.colors.scrimInk
                icon.name: "window-close"
                text: "Close"
                onClicked: viewer.close()
            }
        }
    }

    Component {
        id: picture

        Flickable {
            id: view

            readonly property bool fits: width >= image.implicitWidth && height >= image.implicitHeight

            contentWidth: viewer.zoomed ? Math.max(width, image.implicitWidth) : width
            contentHeight: viewer.zoomed ? Math.max(height, image.implicitHeight) : height
            interactive: viewer.zoomed && !fits
            boundsBehavior: Flickable.StopAtBounds

            Image {
                id: image
                // No sourceSize here: Qt then keeps its own memory limit.
                asynchronous: true
                source: viewer.sourceUrl
                fillMode: viewer.zoomed ? Image.Pad : Image.PreserveAspectFit
                anchors.fill: parent
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: image.status === Image.Ready
                cursorShape: view.fits ? Qt.ArrowCursor : Qt.BlankCursor
                onClicked: {
                    if (view.fits) {
                        return
                    }
                    viewer.zoomed = !viewer.zoomed
                    view.contentX = Math.max(0, (view.contentWidth - view.width) / 2)
                    view.contentY = Math.max(0, (view.contentHeight - view.height) / 2)
                }

                // In place of the pointer
                Rectangle {
                    x: mouse.mouseX - width / 2
                    y: mouse.mouseY - height / 2
                    width: Kirigami.Units.iconSizes.medium + Kirigami.Units.smallSpacing * 2
                    height: width
                    radius: width / 2
                    color: viewer.theme.colors.scrim
                    border.width: 1
                    border.color: viewer.theme.colors.scrimInk
                    visible: mouse.containsMouse && !view.fits

                    Kirigami.Icon {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing * 1.5
                        source: viewer.zoomed ? "zoom-out" : "zoom-in"
                        color: viewer.theme.colors.scrimInk
                        isMask: true
                    }
                }
            }
            Loader {
                x: (view.width - width) / 2
                y: (view.height - height) / 2
                active: image.status === Image.Loading
                sourceComponent: Spinner {
                    theme: viewer.theme
                    ink: viewer.theme.colors.scrimInk
                }
            }
            ViewerProblem {
                theme: viewer.theme
                text: "This picture cannot be shown"
                visible: image.status === Image.Error
            }
        }
    }

    Component {
        id: video

        VideoPlayer {
            id: player
            theme: viewer.theme
            source: viewer.sourceUrl

            ViewerProblem {
                theme: viewer.theme
                text: "This video cannot be played"
                visible: player.failed
            }
        }
    }

    component ViewerProblem: EmptyNote {
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 20)
        icon: "image-missing"
        explanation: "You can still save it."
        ink: theme.colors.scrimInk
        subtleInk: theme.colors.scrimInk
    }
}
