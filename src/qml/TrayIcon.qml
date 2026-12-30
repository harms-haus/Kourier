import Qt.labs.platform as Platform

Platform.SystemTrayIcon {
    id: tray

    // The main window
    required property var app

    function toggleWindow() {
        app.visible = !app.visible
        if (app.visible) {
            app.requestActivate()
        }
    }

    visible: true
    icon.source: "qrc:/svg/kourier.svg"
    tooltip: "Kourier"

    menu: Platform.Menu {
        Platform.MenuItem {
            text: tray.app.visible ? "Hide Window" : "Show Window"
            onTriggered: tray.toggleWindow()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Quit"
            onTriggered: {
                tray.app.actuallyQuit = true
                Qt.quit()
            }
        }
    }

    onActivated: function(reason) {
        if (reason === Platform.SystemTrayIcon.Trigger) {
            tray.toggleWindow()
        }
    }
}
