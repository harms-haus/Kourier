import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Starts the sign-in and shows the emoji to tap on the phone.
T.Dialog {
    id: dialog

    required property var appState
    required property Theme theme
    readonly property bool busy: appState.login_in_progress

    title: "Log in"
    parent: T.Overlay.overlay
    modal: true
    focus: true
    margins: Kirigami.Units.largeSpacing
    padding: theme.panelPadding
    topPadding: 0
    x: Math.round((parent.width - width) / 2)
    y: Math.round((parent.height - height) / 2)
    width: Math.min(parent.width - margins * 2, Kirigami.Units.gridUnit * 24)
    implicitHeight: header.implicitHeight + contentHeight + topPadding + bottomPadding
    closePolicy: T.Popup.CloseOnEscape

    onOpened: {
        appState.status_message = ""
        start.forceActiveFocus(Qt.TabFocusReason)
    }
    onClosed: appState.cancel_login()

    T.Overlay.modal: Rectangle {
        color: dialog.theme.colors.dim
    }
    background: Rectangle {
        radius: dialog.theme.panelRadius
        color: dialog.theme.colors.popup
        border.width: 1
        border.color: dialog.theme.colors.line
    }
    header: Item {
        implicitHeight: Kirigami.Units.gridUnit * 3

        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: dialog.theme.panelPadding
            text: dialog.title
            textFormat: Text.PlainText
            font: dialog.theme.titleFont
            color: dialog.theme.colors.text
        }
        PillButton {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Kirigami.Units.largeSpacing
            theme: dialog.theme
            icon.name: "window-close"
            text: "Close"
            onClicked: dialog.close()
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 2

        Text {
            Layout.fillWidth: true
            text: dialog.appState.status_message.length > 0
                ? dialog.appState.status_message
                : "Sign in with the Google account your phone uses for Google Messages. "
                    + "Your phone then shows a few emoji to confirm it is you."
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: dialog.theme.colors.text
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: dialog.appState.pairing_emoji
            textFormat: Text.PlainText
            color: dialog.theme.colors.text
            font.pixelSize: Kirigami.Units.gridUnit * 5
            visible: text.length > 0
        }
        Loader {
            Layout.alignment: Qt.AlignHCenter
            active: dialog.visible && dialog.busy && dialog.appState.pairing_emoji.length === 0
            visible: active
            sourceComponent: Spinner {
                theme: dialog.theme
            }
        }
        MenuEntry {
            id: remember
            Layout.alignment: Qt.AlignHCenter
            theme: dialog.theme
            text: "Remember this computer"
            checkable: true
            checked: true
            Accessible.role: Accessible.CheckBox
            visible: !dialog.busy
        }
        PillButton {
            id: start
            Layout.alignment: Qt.AlignHCenter
            theme: dialog.theme
            display: T.AbstractButton.TextOnly
            fill: dialog.theme.colors.accent
            ink: dialog.theme.colors.accentInk
            text: "Sign in with Google"
            visible: !dialog.busy
            onClicked: dialog.appState.start_login(remember.checked)
        }
    }
}
