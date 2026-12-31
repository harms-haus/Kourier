import QtQuick
import org.kde.kirigami as Kirigami
import "colors.js" as Colors

// Follows the KDE color scheme. Schemes differ in how far their colors are apart, so anything
// that is read gets adjusted until it can be.
Scheme {
    id: scheme

    // What KDE uses for windows and for lists. Kirigami gives an item no colors until it is on
    // screen, so these are plain objects.
    readonly property QtObject window: QtObject {
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window
    }
    readonly property QtObject view: QtObject {
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.View
    }
    readonly property bool windowIsDarker: Colors.luminance(window.Kirigami.Theme.backgroundColor)
        < Colors.luminance(view.Kirigami.Theme.backgroundColor)
    readonly property list<color> surfaces: [background, panel, field, popup, received]

    function tint(color, amount) {
        return Colors.mix(panel, color, amount)
    }

    // Pastel colors turn gray when they are mixed into a dark panel, so those get darker instead.
    function bubble(color, amount) {
        return Colors.luminance(panel) < Colors.luminance(text) ? Colors.deepen(color, text, 4.8) : tint(color, amount)
    }

    background: windowIsDarker ? window.Kirigami.Theme.backgroundColor : view.Kirigami.Theme.backgroundColor
    panel: windowIsDarker ? view.Kirigami.Theme.backgroundColor : window.Kirigami.Theme.backgroundColor
    field: tint(view.Kirigami.Theme.textColor, 0.07)
    popup: field

    text: Colors.readable(view.Kirigami.Theme.textColor, surfaces, 7)
    subtleText: Colors.readable(view.Kirigami.Theme.disabledTextColor, surfaces, 4.6)
    accent: Colors.readable(view.Kirigami.Theme.highlightColor, surfaces, 4.6)
    link: Colors.readable(view.Kirigami.Theme.linkColor, surfaces, 4.6)
    warning: Colors.readable(view.Kirigami.Theme.neutralTextColor, surfaces, 4.6)
    error: Colors.readable(view.Kirigami.Theme.negativeTextColor, surfaces, 4.6)

    accentInk: Colors.inkOn(accent)

    selected: tint(view.Kirigami.Theme.highlightColor, 0.28)
    selectedInk: Colors.readable(text, [selected], 7)

    received: tint(view.Kirigami.Theme.textColor, 0.1)
    sent: bubble(view.Kirigami.Theme.highlightColor, 0.4)
    sentInk: Colors.readable(text, [sent], 4.6)
    sentSms: bubble(view.Kirigami.Theme.positiveTextColor, 0.35)
    sentSmsInk: Colors.readable(text, [sentSms], 4.6)
    failed: tint(view.Kirigami.Theme.negativeTextColor, 0.35)
    failedInk: Colors.readable(text, [failed], 4.6)

    tip: tint(view.Kirigami.Theme.textColor, 0.22)
    tipInk: Colors.readable(text, [tip], 4.6)
}
