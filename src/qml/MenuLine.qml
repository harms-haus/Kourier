import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

// Parts a menu.
T.MenuSeparator {
    id: line

    required property Theme theme

    height: visible ? implicitHeight : 0
    implicitWidth: Kirigami.Units.gridUnit
    implicitHeight: 1 + topPadding + bottomPadding
    verticalPadding: Kirigami.Units.smallSpacing
    contentItem: Rectangle {
        implicitHeight: 1
        color: line.theme.colors.line
    }
}
