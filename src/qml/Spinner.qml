import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

// Something is on its way. Create it only for as long as that is so.
Item {
    id: spinner

    required property Theme theme
    property color ink: theme.colors.accent
    readonly property real stroke: Math.max(2, width / 12)

    implicitWidth: Kirigami.Units.iconSizes.medium
    implicitHeight: implicitWidth
    Accessible.role: Accessible.ProgressBar
    Accessible.name: "Loading"

    // Not the root, because a shape takes the size of what it draws.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: spinner.ink
            strokeWidth: spinner.stroke
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"

            PathAngleArc {
                centerX: spinner.width / 2
                centerY: spinner.height / 2
                radiusX: (spinner.width - spinner.stroke) / 2
                radiusY: (spinner.height - spinner.stroke) / 2
                startAngle: 0
                sweepAngle: 270
            }
        }
    }

    RotationAnimator on rotation {
        from: 0
        to: 360
        duration: 900
        loops: Animation.Infinite
    }
}
