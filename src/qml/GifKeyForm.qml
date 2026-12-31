import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// Explains and takes the user's own key for GIF searches. It never shows the saved one.
ColumnLayout {
    id: form

    required property var gifs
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

    Controls.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: form.hasKey
            ? "Kourier has a KLIPY key in your desktop keyring. Enter another one to replace it."
            : "GIFs come from KLIPY, which needs a free key of your own. Sign up on their site, "
                + "create a platform under API Keys and copy its key."
    }
    Kirigami.UrlButton {
        text: "Get a key at partner.klipy.com"
        url: "https://partner.klipy.com/"
        activeFocusOnTab: true
    }
    RowLayout {
        Layout.fillWidth: true

        Kirigami.PasswordField {
            id: field
            Layout.fillWidth: true
            placeholderText: "KLIPY key"
            enabled: !form.gifs.busy
            onAccepted: form.save()
        }
        Controls.Button {
            text: "Save"
            icon.name: "document-save"
            enabled: !form.gifs.busy && field.text.trim().length > 0
            onClicked: form.save()
        }
        Controls.Button {
            text: "Remove key"
            icon.name: "edit-delete"
            visible: form.hasKey
            enabled: !form.gifs.busy
            onClicked: form.gifs.remove_key()
        }
    }
}
