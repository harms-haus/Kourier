import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Explains and takes the user's own key for GIF searches. It never shows the saved one.
ColumnLayout {
    id: form

    required property var gifs
    required property Theme theme
    readonly property bool hasKey: gifs.key_state === "saved"

    signal finished()

    function save() {
        if (field.text.trim().length > 0) {
            gifs.save_key(field.text)
        }
    }

    spacing: Kirigami.Units.largeSpacing
    Component.onCompleted: field.forceActiveFocus()

    Connections {
        target: form.gifs
        function onKey_changed() {
            field.clear()
            form.finished()
        }
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: form.theme.colors.text
        text: form.hasKey
            ? "Kourier has a KLIPY key in your desktop keyring. Enter another one to replace it."
            : "GIFs come from KLIPY, which needs a free key of your own. Sign up on their site, "
                + "create a platform under API Keys and copy its key."
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Kirigami.Units.gridUnit * 2.25
        radius: height / 2
        color: form.theme.colors.field
        border.width: field.activeFocus ? form.theme.focusWidth : 0
        border.color: form.theme.colors.accent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
            anchors.rightMargin: Kirigami.Units.smallSpacing

            InputField {
                id: field
                Layout.fillWidth: true
                Layout.fillHeight: true
                theme: form.theme
                placeholderText: "KLIPY key"
                enabled: !form.gifs.busy
                echoMode: reveal.on ? TextInput.Normal : TextInput.Password
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                onAccepted: form.save()
            }
            PillButton {
                id: reveal
                property bool on: false
                theme: form.theme
                size: form.theme.smallIconButton
                icon.name: on ? "password-show-off" : "password-show-on"
                text: on ? "Hide key" : "Show key"
                visible: field.length > 0
                onClicked: on = !on
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        PillButton {
            theme: form.theme
            display: T.AbstractButton.TextOnly
            fill: form.theme.colors.accent
            ink: form.theme.colors.accentInk
            text: "Save"
            enabled: !form.gifs.busy && field.text.trim().length > 0
            onClicked: form.save()
        }
        PillButton {
            theme: form.theme
            display: T.AbstractButton.TextOnly
            fill: form.theme.colors.field
            ink: form.theme.colors.text
            text: "Remove key"
            visible: form.hasKey
            enabled: !form.gifs.busy
            onClicked: form.gifs.remove_key()
        }
        PillButton {
            theme: form.theme
            display: T.AbstractButton.TextOnly
            ink: form.theme.colors.link
            text: "Get a key at partner.klipy.com"
            onClicked: Qt.openUrlExternally("https://partner.klipy.com/")
        }
    }
}
