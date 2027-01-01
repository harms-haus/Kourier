import QtQuick
import org.kourier

// Pastes when the clipboard is here. Prints "RESULT", then what was added, and waits for a moment so
// that the script can look at the files. An argument changes what it does:
//     held     the key repeats
//     many     pastes 20 times at once
//     cancel   stops the check at once
//     pick     adds the files named after it, as the file dialog would
//     quit     quits as many milliseconds after the paste as the next argument says
//     send     adds them, and sends them without a connection
//     show     shows the files named after it, as the chat and the viewer would
Window {
    id: win
    width: 500
    height: 400
    visible: true

    readonly property string mode: Qt.application.arguments[1] ?? ""
    readonly property var files: Qt.application.arguments.slice(2)
    property var results: []
    property bool sending: mode === "send"
    property real last: 0
    property real longestStop: 0
    property real pasteTook: 0

    Pasteboard {
        id: board
        onAdded: url => {
            win.results.push(url)
            dialog.stage(url)
        }
        onFailed: text => win.results.push("note: " + text)
    }
    Theme {
        id: looks
    }
    QtObject {
        id: app
        readonly property MessageList messageListModel: MessageList {}
        function notify(text) { win.results.push("note: " + text) }
    }
    ListModel {
        id: staged
    }
    AttachmentDialog {
        id: dialog
        app: app
        attachments: staged
    }
    Instantiator {
        id: sent
        model: app.messageListModel
        QtObject {
            required property string media_state
            required property string media_url
        }
    }
    Flow {
        anchors.fill: parent
        Repeater {
            model: staged
            StagedFile { theme: looks }
        }
        Repeater {
            model: win.mode === "show" ? win.files : []
            Row {
                id: shown
                required property string modelData
                SafeImage { width: 50; height: 50; source: shown.modelData }
                AnimatedImage { width: 50; height: 50; source: shown.modelData }
                VideoPlayer { width: 50; height: 50; theme: looks; source: shown.modelData }
            }
        }
    }
    TextEdit {
        id: field
        focus: true
    }

    // The longest time the window could not do anything
    Timer {
        interval: 5
        repeat: true
        running: true
        onTriggered: {
            const now = Date.now()
            if (win.last > 0) {
                win.longestStop = Math.max(win.longestStop, now - win.last)
            }
            win.last = now
        }
    }
    Timer {
        interval: 600
        running: win.active
        onTriggered: {
            if (win.mode === "show") {
                // As a file of KDE would warn, and a word that only looks like an address. These have to stay.
                console.warn("file:///usr/lib/qt6/qml/org/kde/Some.qml:5: TypeError")
                console.warn("Could not load color profile: bad header")
            }
            win.longestStop = 0
            const can = board.can_paste()
            const start = Date.now()
            win.last = start
            let taken = true
            if (win.sending) {
                app.messageListModel.load("1")
                checked.start()
            }
            if (win.mode === "pick" || win.sending) {
                win.files.forEach(url => dialog.stage(url))
            } else if (win.mode !== "show") {
                for (let i = 0; i < (win.mode === "many" ? 20 : 1); i++) {
                    taken = board.paste(win.mode === "held")
                }
            }
            win.pasteTook = Date.now() - start
            if (win.mode === "quit") {
                console.log("QUITS")
                early.start()
                return
            }
            if (win.mode === "cancel") {
                board.cancel()
            }
            if (!taken) {
                field.paste()
                win.results.push("text: " + field.text)
            }
            win.results.unshift(can ? "can" : "cannot")
            done.start()
        }
    }
    // After the files were looked at: what shows each one, and then what the chat has of it
    Timer {
        id: checked
        interval: 1000
        onTriggered: {
            for (let i = 0; i < staged.count; i++) {
                win.results.push(staged.get(i).thumbUrl ? "preview" : "no preview")
                app.messageListModel.send_media(staged.get(i).fileUrl, "", "")
            }
            inChat.start()
        }
    }
    Timer {
        id: inChat
        interval: 1000
        onTriggered: {
            for (let i = sent.count - 1; i >= 0; i--) {
                const message = sent.objectAt(i)
                win.results.push(message.media_state + (message.media_url ? " shown" : ""))
            }
            win.sending = false
        }
    }
    Timer {
        id: early
        interval: Number(win.files[0])
        onTriggered: Qt.quit()
    }
    Timer {
        id: done
        interval: 50
        repeat: true
        onTriggered: if (!board.busy && !win.sending) {
            stop()
            // The app takes addresses of files out of what it prints.
            console.log("RESULT " + win.results.join(" | ").replace(/file:/g, "<FILE>"))
            console.log(`TIME paste ${win.pasteTook} ms, longest stop ${win.longestStop} ms`)
            quit.start()
        }
    }
    Timer {
        id: quit
        interval: 700
        onTriggered: {
            win.results.filter(url => url.startsWith("file:")).forEach(url => board.discard(url))
            console.log("DISCARDED")
            late.start()
        }
    }
    Timer {
        id: late
        interval: 300
        onTriggered: Qt.quit()
    }
}
