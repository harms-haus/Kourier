import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// The conversations, with a search field above them.
Kirigami.Page {
    id: page

    // The main window
    required property var app
    readonly property Theme theme: app.theme
    readonly property bool wide: app.wideScreen

    title: "Conversations"
    padding: wide ? theme.panelGap : 0
    // The gap to the conversation belongs to this page, for the handle in it.
    rightPadding: app.pageStack.wideMode ? theme.panelGap : padding
    background: Rectangle {
        color: page.theme.colors.background
    }

    Kirigami.ColumnView.minimumWidth: Kirigami.Units.gridUnit * 16
    Kirigami.ColumnView.maximumWidth: Kirigami.Units.gridUnit * 26
    Kirigami.ColumnView.preferredWidth: Kirigami.Units.gridUnit * 22

    Component.onCompleted: theme.paint(page)

    ColumnResizer {
        parent: page
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: page.rightPadding
        page: page
        visible: page.app.pageStack.wideMode && page.app.pageStack.depth > 1
    }

    Rectangle {
        anchors.fill: parent
        radius: page.wide ? page.theme.panelRadius : 0
        color: page.theme.colors.panel

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            PanelHeader {
                Layout.fillWidth: true
                theme: page.theme
                title: page.title
                button.icon.name: "application-menu-symbolic"
                button.text: "Menu"
                button.onClicked: page.app.menu.open()
            }

            SearchPill {
                id: search
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                theme: page.theme
                hint: "Search conversations…"
                onTextChanged: page.app.searchConversations(text)
                Keys.onDownPressed: list.forceActiveFocus(Qt.TabFocusReason)

                Shortcut {
                    sequences: [StandardKey.Find]
                    onActivated: {
                        if (!page.app.pageStack.wideMode) {
                            page.app.pageStack.currentIndex = 0
                        }
                        search.field.forceActiveFocus(Qt.ShortcutFocusReason)
                        search.field.selectAll()
                    }
                }
            }

            WarningNote {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.largeSpacing
                theme: page.theme
                text: page.app.appState.connection_status
                visible: text.length > 0
            }

            ConversationListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: Kirigami.Units.largeSpacing
                // Keeps rows out of the round corners.
                Layout.bottomMargin: page.theme.panelRadius / 2
                app: page.app

                EmptyNote {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    theme: page.theme
                    visible: list.count === 0 && !page.app.conversationList.loading
                    text: page.app.pendingConversationFilter.length > 0 ? "No conversations found" : "No conversations yet"
                    icon: "dialog-messages"
                }
                Loader {
                    anchors.centerIn: parent
                    active: page.app.conversationList.loading && list.count === 0
                    sourceComponent: Spinner {
                        theme: page.theme
                    }
                }
            }
        }
    }
}
