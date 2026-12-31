import QtQuick
import org.kde.kirigami as Kirigami

// How the window looks: the colors, and the corners, gaps and text sizes that several parts share.
QtObject {
    id: theme

    // "google" or "system"
    property string choice: "google"

    readonly property Scheme google: GoogleScheme {}
    readonly property Scheme system: SystemScheme {}
    readonly property Scheme colors: choice === "system" ? system : google

    readonly property real panelRadius: Kirigami.Units.gridUnit * 1.25
    readonly property real bubbleRadius: Kirigami.Units.gridUnit
    // Where two bubbles of a group meet
    readonly property real tightRadius: Kirigami.Units.smallSpacing
    readonly property real cardRadius: bubbleRadius - cardMargin

    readonly property real popupRadius: Kirigami.Units.largeSpacing * 1.5
    readonly property real tipRadius: Kirigami.Units.mediumSpacing

    // Around the panels
    readonly property real panelGap: Kirigami.Units.mediumSpacing + Kirigami.Units.smallSpacing / 2
    // Between the edge of a panel and what is in it
    readonly property real panelPadding: Kirigami.Units.largeSpacing * 2
    readonly property real groupGap: Kirigami.Units.largeSpacing * 1.5
    readonly property real bubbleGap: Math.max(2, Math.round(Kirigami.Units.smallSpacing / 2))
    readonly property real bubblePadding: Math.round(Kirigami.Units.gridUnit * 0.75)
    // Above and below the text of a bubble
    readonly property real textPadding: Math.round(Kirigami.Units.gridUnit * 0.45)
    readonly property real cardMargin: Kirigami.Units.smallSpacing
    readonly property real focusWidth: 2

    readonly property real iconButton: Kirigami.Units.gridUnit * 2
    readonly property real smallIconButton: Math.round(Kirigami.Units.gridUnit * 1.6)
    readonly property real smallAvatar: Math.round(Kirigami.Units.gridUnit * 1.75)
    readonly property real headerAvatar: Kirigami.Units.gridUnit * 2
    readonly property real avatar: Math.round(Kirigami.Units.gridUnit * 2.5)

    readonly property font captionFont: Qt.font({
        family: Kirigami.Theme.defaultFont.family,
        pointSize: Math.max(Kirigami.Theme.smallFont.pointSize, Kirigami.Theme.defaultFont.pointSize * 0.9)
    })
    readonly property FontMetrics captionMetrics: FontMetrics {
        font: theme.captionFont
    }
    readonly property font titleFont: Qt.font({
        family: Kirigami.Theme.defaultFont.family,
        pointSize: Kirigami.Theme.defaultFont.pointSize * 1.35,
        weight: Font.Medium
    })

    // Gives these colors to labels, icons and controls from elsewhere that are inside `item`.
    function paint(item) {
        const set = item.Kirigami.Theme
        set.inherit = false
        set.backgroundColor = Qt.binding(() => colors.panel)
        set.alternateBackgroundColor = Qt.binding(() => colors.field)
        set.textColor = Qt.binding(() => colors.text)
        set.disabledTextColor = Qt.binding(() => colors.subtleText)
        set.highlightColor = Qt.binding(() => colors.accent)
        set.highlightedTextColor = Qt.binding(() => colors.accentInk)
        set.focusColor = Qt.binding(() => colors.accent)
        set.hoverColor = Qt.binding(() => colors.accent)
        set.activeTextColor = Qt.binding(() => colors.accent)
        set.linkColor = Qt.binding(() => colors.link)
        set.negativeTextColor = Qt.binding(() => colors.error)
        set.neutralTextColor = Qt.binding(() => colors.warning)
    }
}
