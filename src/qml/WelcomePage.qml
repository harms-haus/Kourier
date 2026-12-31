import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// What the window shows before there is a login.
Kirigami.Page {
    id: page

    // The main window
    required property var app
    readonly property Theme theme: app.theme
    readonly property bool wide: app.wideScreen

    signal loginRequested()

    title: "Welcome"
    padding: wide ? theme.panelGap : 0
    background: Rectangle {
        color: page.theme.colors.background
    }

    Rectangle {
        anchors.fill: parent
        radius: page.wide ? page.theme.panelRadius : 0
        color: page.theme.colors.panel

        PanelHeader {
            width: parent.width
            theme: page.theme
            button.icon.name: "application-menu-symbolic"
            button.text: "Menu"
            button.onClicked: page.app.menu.open()
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 22)
            spacing: Kirigami.Units.gridUnit

            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.enormous
                Layout.preferredHeight: Kirigami.Units.iconSizes.enormous
                source: "qrc:/svg/kourier.svg"
            }
            EmptyNote {
                Layout.fillWidth: true
                theme: page.theme
                text: "Welcome to Kourier"
                explanation: "An unofficial native KDE client for Google Messages."
            }
            PillButton {
                Layout.alignment: Qt.AlignHCenter
                theme: page.theme
                display: T.AbstractButton.TextOnly
                fill: page.theme.colors.accent
                ink: page.theme.colors.accentInk
                text: "Log in"
                enabled: !page.app.appState.login_in_progress
                onClicked: page.loginRequested()
            }
        }
    }
}
