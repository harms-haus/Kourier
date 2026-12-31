import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// A menu of `MenuEntry` and `MenuLine`.
T.Menu {
    id: menu

    required property Theme theme

    margins: Kirigami.Units.smallSpacing
    padding: Kirigami.Units.smallSpacing
    implicitWidth: Math.max(Kirigami.Units.gridUnit * 9, contentWidth + leftPadding + rightPadding)
    implicitHeight: contentHeight + topPadding + bottomPadding
    // The one below the pointer may be on the message or in the text it is for.
    modal: true
    dim: false

    contentItem: ListView {
        implicitHeight: contentHeight
        model: menu.contentModel
        currentIndex: menu.currentIndex
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        T.ScrollBar.vertical: ThinScrollBar {
            theme: menu.theme
        }
    }
    background: Rectangle {
        radius: menu.theme.popupRadius
        color: menu.theme.colors.popup
        border.width: 1
        border.color: menu.theme.colors.line
    }
}
