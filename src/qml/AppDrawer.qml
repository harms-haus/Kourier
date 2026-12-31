import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// The menu of the window.
T.Drawer {
    id: drawer

    // The main window
    required property var app
    readonly property Theme theme: app.theme

    parent: T.Overlay.overlay
    width: Math.min(Kirigami.Units.gridUnit * 16, app.width * 0.85)
    height: app.height
    padding: Kirigami.Units.largeSpacing

    enter: Transition {
        NumberAnimation {
            property: "position"
            to: 1
            duration: Kirigami.Units.longDuration
            easing.type: Easing.OutCubic
        }
    }
    exit: Transition {
        NumberAnimation {
            property: "position"
            to: 0
            duration: Kirigami.Units.shortDuration
            easing.type: Easing.InCubic
        }
    }

    T.Overlay.modal: Rectangle {
        color: drawer.theme.colors.dim
    }
    background: Rectangle {
        color: drawer.theme.colors.panel
        topRightRadius: drawer.theme.panelRadius
        bottomRightRadius: drawer.theme.panelRadius
    }

    contentItem: Flickable {
        contentHeight: column.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: column
            width: parent.width

            Text {
                padding: Kirigami.Units.largeSpacing
                text: "Kourier"
                textFormat: Text.PlainText
                font: drawer.theme.titleFont
                color: drawer.theme.colors.text
            }
            Text {
                padding: Kirigami.Units.largeSpacing
                bottomPadding: Kirigami.Units.smallSpacing
                text: "Colors"
                textFormat: Text.PlainText
                font: drawer.theme.captionFont
                color: drawer.theme.colors.subtleText
            }
            Flow {
                width: parent.width
                leftPadding: Kirigami.Units.largeSpacing
                bottomPadding: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: [{ choice: "google", name: "Google dark" }, { choice: "system", name: "System colors" }]

                    PillButton {
                        required property var modelData
                        readonly property bool chosen: drawer.app.settings.colors === modelData.choice

                        theme: drawer.theme
                        display: T.AbstractButton.TextOnly
                        fill: chosen ? drawer.theme.colors.selected : drawer.theme.colors.field
                        ink: chosen ? drawer.theme.colors.selectedInk : drawer.theme.colors.text
                        text: modelData.name
                        Accessible.role: Accessible.RadioButton
                        Accessible.checkable: true
                        Accessible.checked: chosen
                        onClicked: drawer.app.settings.colors = modelData.choice
                    }
                }
            }
            MenuEntry {
                width: parent.width
                theme: drawer.theme
                text: "Link previews"
                checkable: true
                checked: drawer.app.settings.linkPreviews
                Accessible.role: Accessible.CheckBox
                onToggled: drawer.app.settings.linkPreviews = checked

                Tip {
                    theme: drawer.theme
                    text: "Kourier contacts each linked site when a message with a link is on screen."
                    shown: parent.hovered
                }
            }
            MenuEntry {
                width: parent.width
                theme: drawer.theme
                text: "Refresh"
                icon.name: "view-refresh"
                onClicked: {
                    drawer.close()
                    drawer.app.appState.activate()
                }
            }
            MenuEntry {
                width: parent.width
                theme: drawer.theme
                text: "Clear cache"
                icon.name: "edit-clear"
                onClicked: {
                    drawer.close()
                    drawer.app.appState.clear_cache()
                    drawer.app.notify("Cache cleared", "short")
                }
            }
            MenuEntry {
                width: parent.width
                theme: drawer.theme
                text: "Log out"
                icon.name: "system-log-out"
                onClicked: {
                    drawer.close()
                    drawer.app.closeConversation()
                    drawer.app.appState.logout()
                }
            }
        }
    }
}
