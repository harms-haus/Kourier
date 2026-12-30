import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Controls.Dialog {
    id: loginDialog

    required property var appState

    title: "Log in"
    modal: true
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    standardButtons: Controls.Dialog.Close
    width: Math.min(parent.width * 0.9, Kirigami.Units.gridUnit * 26)

    onOpened: appState.status_message = ""
    onClosed: appState.cancel_login()

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Controls.Label {
            text: loginDialog.appState.status_message.length > 0
                ? loginDialog.appState.status_message
                : "Sign in with the Google account your phone uses for Google Messages. "
                    + "Your phone then shows a few emoji to confirm it is you."
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Controls.Label {
            text: loginDialog.appState.pairing_emoji
            textFormat: Text.PlainText
            font.pixelSize: Kirigami.Units.gridUnit * 6
            visible: text.length > 0
            Layout.alignment: Qt.AlignHCenter
        }

        Controls.BusyIndicator {
            visible: loginDialog.appState.login_in_progress
                && loginDialog.appState.pairing_emoji.length === 0
            Layout.alignment: Qt.AlignHCenter
        }

        Controls.CheckBox {
            id: rememberDevice
            text: "Remember this computer"
            checked: true
            visible: !loginDialog.appState.login_in_progress
            Layout.alignment: Qt.AlignHCenter
        }

        Controls.Button {
            text: "Sign in with Google"
            icon.name: "system-log-in"
            visible: !loginDialog.appState.login_in_progress
            Layout.alignment: Qt.AlignHCenter
            onClicked: loginDialog.appState.start_login(rememberDevice.checked)
        }
    }
}
