import QtQuick
import org.kde.kirigami as Kirigami

// Changes the width of a page by dragging the gap at its right side.
MouseArea {
    id: resizer

    required property Kirigami.Page page

    // Where in the gap the button went down, so that the page does not jump
    property real grip: 0

    cursorShape: Qt.SplitHCursor
    preventStealing: true
    onPressed: mouse => grip = width - mouse.x
    onPressedChanged: page.Kirigami.ColumnView.interactiveResizing = pressed
    onPositionChanged: mouse => {
        const column = page.Kirigami.ColumnView
        const wanted = mapToItem(page, mouse.x, 0).x + grip
        column.preferredWidth = Math.max(column.minimumWidth, Math.min(column.maximumWidth, wanted))
    }
}
