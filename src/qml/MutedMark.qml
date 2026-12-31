import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

// A bell with a line through it. The icon themes draw theirs too faint.
Item {
    id: mark

    required property color ink

    implicitWidth: Kirigami.Units.iconSizes.small
    implicitHeight: implicitWidth
    Accessible.role: Accessible.Graphic
    Accessible.name: "Muted"

    // Drawn on a square of 16
    Shape {
        width: 16
        height: 16
        scale: mark.width / 16
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: mark.ink
            strokeWidth: 1.4
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathSvg {
                path: "M 3 12 H 13 L 11.8 10 V 6.5 A 3.8 3.8 0 0 0 4.2 6.5 V 10 Z M 6.6 14.4 H 9.4 M 2 2 L 14 14"
            }
        }
    }
}
