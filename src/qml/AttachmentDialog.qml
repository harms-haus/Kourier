import QtQuick
import QtQuick.Dialogs

// Adds files to the message being written.
FileDialog {
    id: dialog

    // The main window
    required property var app
    required property ListModel attachments

    function stage(url) {
        const maxBytes = 100 * 1024 * 1024 // The RCS limit
        const size = app.messageListModel.get_file_size(url)
        if (size < 0) {
            app.notify("Could not read this. Folders cannot be added.", "short")
            return
        }
        if (size > maxBytes) {
            app.notify(`File too large: ${(size / 1048576).toFixed(1)} MB (RCS limit is 100 MB)`, "long")
            return
        }
        attachments.append({ fileUrl: url, thumbUrl: "" })
        // Anything else would only give a warning.
        if (/\.(mp4|webm|3gp|3g2|png|jpe?g|gif|webp|bmp|tiff?|hei[cf]|avif)$/i.test(url)) {
            app.messageListModel.request_thumbnail(url)
        }
    }

    readonly property Connections previews: Connections {
        target: dialog.app.messageListModel
        function onThumbnail_ready(fileUrl, thumbnailUrl) {
            for (let i = 0; i < dialog.attachments.count; i++) {
                if (dialog.attachments.get(i).fileUrl === fileUrl) {
                    dialog.attachments.setProperty(i, "thumbUrl", thumbnailUrl)
                }
            }
        }
    }

    title: "Select Attachment"
    nameFilters: ["All media (*.png *.jpg *.jpeg *.gif *.webp *.mp4 *.webm *.3gp)", "Images (*.png *.jpg *.jpeg *.gif *.webp)", "Videos (*.mp4 *.webm *.3gp)", "All files (*)"]
    onAccepted: {
        const url = String(selectedFile)
        if (url.length > 0) {
            stage(url)
        }
    }
}
