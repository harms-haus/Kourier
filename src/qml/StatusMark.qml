import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "text.js" as TextTools

// How far my message got: one circle for sent, two for delivered, two filled ones for read, and a clock
// while it is on its way. It hangs on the bubble, so it has the color of the panel around it.
Rectangle {
    id: mark

    required property Theme theme
    // As the model has it
    required property string delivery

    readonly property bool pair: delivery === "received" || delivery === "read"
    readonly property real disc: Math.round(Kirigami.Units.gridUnit * 0.75)
    readonly property real edge: 2

    width: disc + edge * 2 + (pair ? Math.round(disc * 0.75) : 0)
    height: disc + edge * 2
    radius: height / 2
    color: theme.colors.panel

    Accessible.role: Accessible.StaticText
    Accessible.name: TextTools.deliveryName(delivery)

    component Disc: Rectangle {
        id: circle
        required property color ink
        required property color paper
        property bool filled: false
        property bool clock: false

        height: width
        radius: width / 2
        color: filled ? ink : paper
        border.width: 1.25
        border.color: ink

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: circle.filled ? circle.paper : circle.ink
                strokeWidth: 1.4
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                scale: Qt.size(circle.width / 12, circle.width / 12)
                PathSvg { path: circle.clock ? "M6 3.4 V6.2 L7.9 7.3" : "M3.6 6.2 L5.3 7.9 L8.5 4.5" }
            }
        }
    }

    Loader {
        x: mark.edge
        y: mark.edge
        active: mark.pair
        sourceComponent: Disc {
            width: mark.disc
            ink: mark.theme.colors.subtleText
            paper: mark.color
            filled: mark.delivery === "read"
        }
    }
    // Keeps the two circles apart.
    Rectangle {
        anchors.centerIn: front
        visible: mark.pair
        width: front.width + 2
        height: width
        radius: width / 2
        color: mark.color
    }
    Disc {
        id: front
        x: mark.width - mark.edge - width
        y: mark.edge
        width: mark.disc
        ink: mark.theme.colors.subtleText
        paper: mark.color
        filled: mark.delivery === "read"
        clock: mark.delivery === "sending"
    }

    HoverHandler {
        id: hover
    }
    Tip {
        theme: mark.theme
        text: mark.Accessible.name
        shown: hover.hovered
    }
}
